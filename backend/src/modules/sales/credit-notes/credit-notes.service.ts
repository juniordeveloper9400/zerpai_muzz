import {
  Injectable,
  InternalServerErrorException,
  NotFoundException,
} from "@nestjs/common";
import { TenantContext } from "../../../common/middleware/tenant.middleware";
import { SupabaseService } from "../../supabase/supabase.service";
import { CreateCreditNoteDto } from "./dto/create-credit-note.dto";

export { CreateCreditNoteDto };

@Injectable()
export class CreditNotesService {
  constructor(private readonly supabaseService: SupabaseService) {}

  async findAll(
    tenant: TenantContext,
    page = 1,
    limit = 100,
    search?: string,
    status?: string,
  ) {
    let query = this.supabaseService
      .getClient()
      .from("credit_notes")
      .select(
        `
        id,
        credit_note_number,
        reference_number,
        credit_note_date,
        status,
        grand_total,
        subtotal,
        tax_total,
        source_type,
        source_id,
        created_at,
        customer:customers(id, display_name, customer_number),
        items:credit_note_items(
          id,
          quantity,
          rate,
          line_total,
          description,
          product:products(id, product_name, item_code)
        )
      `,
        { count: "exact" },
      )
      .eq("entity_id", tenant.entityId)
      .order("credit_note_date", { ascending: false })
      .range((page - 1) * limit, page * limit - 1);

    if (status) {
      query = query.eq("status", status.toUpperCase());
    }

    if (search) {
      query = query.or(
        `credit_note_number.ilike.%${search}%,reference_number.ilike.%${search}%`,
      );
    }

    const { data, error, count } = await query;
    if (error) throw new InternalServerErrorException(error.message);

    return { data: data ?? [], total: count ?? 0, page, limit };
  }

  async create(dto: CreateCreditNoteDto, tenant: TenantContext) {
    const supabase = this.supabaseService.getClient();

    const { data: cn, error: cnError } = await supabase
      .from("credit_notes")
      .insert({
        entity_id: tenant.entityId,
        customer_id: dto.customerId,
        credit_note_number: dto.creditNoteNumber,
        reference_number: dto.referenceNumber ?? null,
        credit_note_date:
          dto.creditNoteDate ?? new Date().toISOString().split("T")[0],
        status: dto.status,
        grand_total: dto.grandTotal,
        subtotal: dto.subTotal ?? 0,
        tax_total: dto.taxTotal ?? 0,
        shipping_charges: dto.shippingAmount ?? 0,
        adjustment_amount: dto.adjustmentAmount ?? 0,
        tds_total: dto.tdsTotal ?? 0,
        tcs_total: dto.tcsTotal ?? 0,
        customer_notes: dto.customerNotes ?? null,
        terms_conditions: dto.termsAndConditions ?? null,
      })
      .select("id")
      .single();

    if (cnError) {
      throw new Error(`Failed to create credit note: ${cnError.message}`);
    }

    const validItems = (dto.items ?? []).filter((item) => item.productId);
    if (validItems.length > 0) {
      const itemRows = validItems.map((item) => ({
        credit_note_id: cn.id,
        product_id: item.productId,
        description: item.description ?? null,
        quantity: item.quantity,
        rate: item.rate,
        discount_type: item.discountType ?? "PERCENTAGE",
        discount_value: item.discountValue ?? 0,
        discount_amount: item.discountAmount ?? 0,
        taxable_amount: item.taxableAmount ?? item.lineTotal,
        tax_percentage: item.taxPercentage ?? 0,
        tax_amount: item.taxAmount ?? 0,
        line_total: item.lineTotal,
      }));

      const { error: itemsError } = await supabase
        .from("credit_note_items")
        .insert(itemRows);

      if (itemsError) {
        throw new Error(
          `Failed to create credit note items: ${itemsError.message}`,
        );
      }
    }

    // An approved credit note is an accounting event: goods come back on the
    // books. A draft is not posted until it is approved.
    if (dto.status === "APPROVED") {
      await this.postAccountingLedger(cn.id, dto, tenant);
    }

    return { id: cn.id, status: dto.status };
  }

  /**
   * Writes the credit note into `batch_transactions` as `CREDIT_NOTE` rows.
   *
   * That table is the accounting ledger behind `v_accounting_stock`, which sums
   * `qty_in - qty_out` over BILL / INVOICE / CREDIT_NOTE / VENDOR_CREDIT /
   * ADJUSTMENT / TRANSFER_*. A credit note reverses an INVOICE (which posts
   * `qty_out`), so it posts `qty_in`.
   *
   * This is deliberately separate from physical stock: the sales return receive
   * already added the goods to `batch_stock_layers` under
   * `SALES_RETURN_RECEIVES`, a type the accounting view excludes. The two
   * ledgers do not double count.
   *
   * A credit note carries no batch detail, but `batch_transactions.batch_id` is
   * NOT NULL — so the batches are taken from the originating return's receive.
   * Failures here are logged rather than thrown: the credit note itself is
   * already committed, and losing it would be worse than a missing ledger row
   * that can be reposted.
   */
  private async postAccountingLedger(
    creditNoteId: string,
    dto: CreateCreditNoteDto,
    tenant: TenantContext,
  ) {
    try {
      const supabase = this.supabaseService.getClient();
      const allocations = await this.resolveBatchAllocations(dto, tenant);
      if (allocations.length === 0) return;

      const rows = allocations.map((a) => ({
        batch_id: a.batchId,
        layer_id: a.layerId ?? null,
        product_id: a.productId,
        entity_id: tenant.entityId,
        warehouse_id: a.warehouseId,
        bin_id: a.binId ?? null,
        trans_type: "CREDIT_NOTE",
        qty_in: a.quantity,
        qty_out: 0,
        rate: a.rate,
        ref_id: creditNoteId,
        ref_no: dto.creditNoteNumber,
      }));

      const { error } = await supabase.from("batch_transactions").insert(rows);
      if (error) {
        console.error(
          `Credit note ${dto.creditNoteNumber}: failed to post accounting ledger — ${error.message}`,
        );
      }
    } catch (e) {
      console.error(
        `Credit note ${dto.creditNoteNumber}: failed to post accounting ledger`,
        e,
      );
    }
  }

  /**
   * Maps each credited line onto the batches it came back on.
   *
   * Quantities are drawn from the receive batches for that product in order,
   * so crediting less than was received consumes the earliest batches first and
   * never posts more than actually came back.
   */
  private async resolveBatchAllocations(
    dto: CreateCreditNoteDto,
    tenant: TenantContext,
  ): Promise<
    Array<{
      batchId: string;
      layerId?: string | null;
      binId?: string | null;
      warehouseId: string;
      productId: string;
      quantity: number;
      rate: number;
    }>
  > {
    const supabase = this.supabaseService.getClient();
    const result: Array<{
      batchId: string;
      layerId?: string | null;
      binId?: string | null;
      warehouseId: string;
      productId: string;
      quantity: number;
      rate: number;
    }> = [];

    if (!dto.fromRmaNumber) return result;

    const { data: salesReturn } = await supabase
      .from("sales_returns")
      .select("id")
      .eq("rma_number", dto.fromRmaNumber)
      .eq("entity_id", tenant.entityId)
      .maybeSingle();

    if (!salesReturn) return result;

    const { data: receives } = await supabase
      .from("sales_return_receives")
      .select(
        "id, items:sales_return_receive_items(product_id, batches:sales_return_receive_batches(*))",
      )
      .eq("sales_return_id", salesReturn.id)
      .eq("entity_id", tenant.entityId);

    // product_id -> the batches it was received on, oldest receive first.
    const batchesByProduct = new Map<string, any[]>();
    for (const receive of receives ?? []) {
      for (const item of (receive as any).items ?? []) {
        const productId = item.product_id as string;
        const list = batchesByProduct.get(productId) ?? [];
        list.push(...(item.batches ?? []));
        batchesByProduct.set(productId, list);
      }
    }

    for (const line of dto.items ?? []) {
      let remaining = Number(line.quantity ?? 0);
      if (remaining <= 0) continue;

      // An explicitly supplied batch wins over the receive lookup.
      const candidates = line.batchId
        ? (batchesByProduct.get(line.productId) ?? []).filter(
            (b) => b.batch_id === line.batchId,
          )
        : (batchesByProduct.get(line.productId) ?? []);

      for (const batch of candidates) {
        if (remaining <= 0) break;
        const warehouseId = batch.warehouse_id ?? dto.warehouseId;
        if (!batch.batch_id || !warehouseId) continue;

        const available =
          Number(batch.quantity ?? 0) + Number(batch.foc_quantity ?? 0);
        if (available <= 0) continue;

        const take = Math.min(remaining, available);
        result.push({
          batchId: batch.batch_id,
          layerId: batch.layer_id,
          binId: batch.bin_id,
          warehouseId,
          productId: line.productId,
          quantity: take,
          rate: Number(line.rate ?? 0),
        });
        remaining -= take;
      }
    }

    return result;
  }

  async findOne(id: string, tenant: TenantContext) {
    const { data, error } = await this.supabaseService
      .getClient()
      .from("credit_notes")
      .select(
        `
        *,
        customer:customers(id, display_name, customer_number, email, phone),
        items:credit_note_items(
          id,
          product_id,
          quantity,
          rate,
          discount_type,
          discount_value,
          discount_amount,
          tax_percentage,
          tax_amount,
          line_total,
          description,
          product:products(id, product_name, item_code, sku, hsn_sac_code, sales_description, selling_price, cost_price)
        )
      `,
      )
      .eq("id", id)
      .eq("entity_id", tenant.entityId)
      .single();

    if (error) throw new InternalServerErrorException(error.message);
    return data;
  }

  async update(id: string, dto: CreateCreditNoteDto, tenant: TenantContext) {
    const supabase = this.supabaseService.getClient();

    // Confirm ownership before touching anything — the item/ledger deletes key
    // off ids alone and would otherwise reach across tenants.
    const { data: owned, error: ownerError } = await supabase
      .from("credit_notes")
      .select("id")
      .eq("id", id)
      .eq("entity_id", tenant.entityId)
      .maybeSingle();

    if (ownerError) throw new InternalServerErrorException(ownerError.message);
    if (!owned) throw new NotFoundException(`Credit Note ${id} not found`);

    const { error: headerError } = await supabase
      .from("credit_notes")
      .update({
        customer_id: dto.customerId,
        credit_note_number: dto.creditNoteNumber,
        reference_number: dto.referenceNumber ?? null,
        credit_note_date:
          dto.creditNoteDate ?? new Date().toISOString().split("T")[0],
        status: dto.status,
        grand_total: dto.grandTotal,
        subtotal: dto.subTotal ?? 0,
        tax_total: dto.taxTotal ?? 0,
        shipping_charges: dto.shippingAmount ?? 0,
        adjustment_amount: dto.adjustmentAmount ?? 0,
        tds_total: dto.tdsTotal ?? 0,
        tcs_total: dto.tcsTotal ?? 0,
        customer_notes: dto.customerNotes ?? null,
        terms_conditions: dto.termsAndConditions ?? null,
      })
      .eq("id", id)
      .eq("entity_id", tenant.entityId);

    if (headerError) {
      throw new InternalServerErrorException(
        `Failed to update credit note: ${headerError.message}`,
      );
    }

    // Replace the line set wholesale — simplest way to reconcile added,
    // removed and edited lines in one pass.
    const { error: delItemsError } = await supabase
      .from("credit_note_items")
      .delete()
      .eq("credit_note_id", id);

    if (delItemsError) {
      throw new InternalServerErrorException(
        `Failed to update credit note items: ${delItemsError.message}`,
      );
    }

    const validItems = (dto.items ?? []).filter((item) => item.productId);
    if (validItems.length > 0) {
      const itemRows = validItems.map((item) => ({
        credit_note_id: id,
        product_id: item.productId,
        description: item.description ?? null,
        quantity: item.quantity,
        rate: item.rate,
        discount_type: item.discountType ?? "PERCENTAGE",
        discount_value: item.discountValue ?? 0,
        discount_amount: item.discountAmount ?? 0,
        taxable_amount: item.taxableAmount ?? item.lineTotal,
        tax_percentage: item.taxPercentage ?? 0,
        tax_amount: item.taxAmount ?? 0,
        line_total: item.lineTotal,
      }));

      const { error: itemsError } = await supabase
        .from("credit_note_items")
        .insert(itemRows);

      if (itemsError) {
        throw new InternalServerErrorException(
          `Failed to update credit note items: ${itemsError.message}`,
        );
      }
    }

    // Re-post the accounting ledger: drop the note's prior CREDIT_NOTE rows,
    // then repost only if the edited note is approved. A draft posts nothing.
    const { error: ledgerDelError } = await supabase
      .from("batch_transactions")
      .delete()
      .eq("ref_id", id)
      .eq("trans_type", "CREDIT_NOTE")
      .eq("entity_id", tenant.entityId);

    if (ledgerDelError) {
      throw new InternalServerErrorException(
        `Failed to reset credit note ledger: ${ledgerDelError.message}`,
      );
    }

    if (dto.status === "APPROVED") {
      await this.postAccountingLedger(id, dto, tenant);
    }

    return { id, status: dto.status };
  }

  async remove(id: string, tenant: TenantContext) {
    const supabase = this.supabaseService.getClient();

    // Confirm the note belongs to this tenant before deleting anything. The
    // child deletes below key off credit_note_id / ref_id alone, so without
    // this an id from another org would have its items and ledger rows removed
    // even though the header delete would then match nothing.
    const { data: owned, error: ownerError } = await supabase
      .from("credit_notes")
      .select("id")
      .eq("id", id)
      .eq("entity_id", tenant.entityId)
      .maybeSingle();

    if (ownerError) {
      throw new InternalServerErrorException(ownerError.message);
    }
    if (!owned) {
      throw new NotFoundException(`Credit Note ${id} not found`);
    }

    // Reverse the accounting ledger this note posted when approved. Scoped by
    // trans_type so only the credit note's own rows go, never another doc's.
    const { error: ledgerError } = await supabase
      .from("batch_transactions")
      .delete()
      .eq("ref_id", id)
      .eq("trans_type", "CREDIT_NOTE")
      .eq("entity_id", tenant.entityId);

    if (ledgerError) {
      throw new InternalServerErrorException(
        `Failed to delete credit note ledger entries: ${ledgerError.message}`,
      );
    }

    const { error: itemsError } = await supabase
      .from("credit_note_items")
      .delete()
      .eq("credit_note_id", id);

    if (itemsError) {
      throw new InternalServerErrorException(
        `Failed to delete credit note items: ${itemsError.message}`,
      );
    }

    const { error } = await supabase
      .from("credit_notes")
      .delete()
      .eq("id", id)
      .eq("entity_id", tenant.entityId);

    if (error) {
      throw new InternalServerErrorException(
        `Failed to delete credit note: ${error.message}`,
      );
    }

    return { message: "Credit note deleted successfully" };
  }
}
