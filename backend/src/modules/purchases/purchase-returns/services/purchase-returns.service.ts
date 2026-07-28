import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from "@nestjs/common";
import { TenantContext } from "../../../../common/middleware/tenant.middleware";
import { SupabaseService } from "../../../supabase/supabase.service";
import {
  CreatePurchaseReturnDto,
  CreatePurchaseReturnItemDto,
} from "../dto/create-purchase-return.dto";
import { UpdatePurchaseReturnDto } from "../dto/update-purchase-return.dto";

/**
 * Row shapes are deliberately loose: the Supabase client returns `any` for
 * embedded selects, and the mapping functions below are the single place where
 * that shape is pinned down.
 */
type Row = Record<string, any>;

@Injectable()
export class PurchaseReturnsService {
  constructor(private readonly supabaseService: SupabaseService) {}

  private get client() {
    return this.supabaseService.getClient();
  }

  private escapeRegExp(value: string) {
    return value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  }

  // ---------------------------------------------------------------------------
  // Numbering
  // ---------------------------------------------------------------------------

  private async getNextReturnNumber(
    tenant: TenantContext,
    prefix: string = "PRT-",
  ) {
    const safePrefix = prefix || "PRT-";
    const regexPattern = `^${this.escapeRegExp(safePrefix)}[0-9]+$`;

    const { data, error } = await this.client
      .from("purchase_returns")
      .select("purchase_return_number")
      .eq("entity_id", tenant.entityId)
      .filter("purchase_return_number", "match", regexPattern)
      .order("purchase_return_number", { ascending: false })
      .limit(1000);

    if (error) {
      throw new Error(
        `Failed to generate next purchase return number: ${error.message}`,
      );
    }

    let maxNumber = 0;
    for (const row of data ?? []) {
      const match = (row.purchase_return_number as string)?.match(/(\d+)$/);
      if (match) {
        const num = Number.parseInt(match[1], 10);
        if (num > maxNumber) maxNumber = num;
      }
    }

    const nextNumber = maxNumber + 1;
    const formatted = `${safePrefix}${nextNumber.toString().padStart(5, "0")}`;
    // `number` mirrors what the Flutter repository reads off this endpoint.
    return { prefix: safePrefix, nextNumber, formatted, number: formatted };
  }

  async getNextNumber(tenant: TenantContext, prefix?: string) {
    return this.getNextReturnNumber(tenant, prefix ?? "PRT-");
  }

  /**
   * Honours a caller-supplied number when it is free, otherwise generates the
   * next one in that series. Prevents a duplicate when two drafts are saved
   * from stale forms.
   */
  private async resolveCreateNumber(
    requestedRaw: string | undefined,
    tenant: TenantContext,
  ) {
    const requested = requestedRaw?.toString().trim();
    if (!requested) {
      return (await this.getNextReturnNumber(tenant, "PRT-")).formatted;
    }

    const { count, error } = await this.client
      .from("purchase_returns")
      .select("id", { count: "exact", head: true })
      .eq("entity_id", tenant.entityId)
      .eq("purchase_return_number", requested);

    if (error) {
      throw new Error(
        `Failed to validate purchase return number uniqueness: ${error.message}`,
      );
    }

    if ((count ?? 0) === 0) return requested;

    const inferredPrefix = requested.match(/^(.*?)(\d+)$/)?.[1] || "PRT-";
    return (await this.getNextReturnNumber(tenant, inferredPrefix)).formatted;
  }

  // ---------------------------------------------------------------------------
  // API shape <-> DB column translation
  //
  // The Flutter model predates the table, so the names diverge. Everything that
  // crosses the wire is normalised here rather than at each call site.
  // ---------------------------------------------------------------------------

  private toHeaderRow(
    dto: CreatePurchaseReturnDto | UpdatePurchaseReturnDto,
    tenant: TenantContext,
  ): Row {
    const row: Row = { entity_id: tenant.entityId };

    // purchase_order_* / purchase_receive_* / *_name are display-only echoes
    // with no column on purchase_returns; deliberately dropped.
    if (dto.return_date !== undefined)
      row.purchase_return_date = dto.return_date
        ? dto.return_date.slice(0, 10)
        : null;
    if (dto.vendor_id !== undefined) row.vendor_id = dto.vendor_id || null;
    if (dto.bill_id !== undefined) row.bill_id = dto.bill_id || null;
    if (dto.warehouse_id !== undefined)
      row.warehouse_id = dto.warehouse_id || null;
    if (dto.status !== undefined) row.status = dto.status;
    if (dto.notes !== undefined) row.notes = dto.notes;
    if (dto.reason !== undefined) row.reason = dto.reason;
    if (dto.subject !== undefined) row.subject = dto.subject;
    if (dto.reference_number !== undefined)
      row.reference_number = dto.reference_number;
    if (dto.subtotal !== undefined) row.subtotal = dto.subtotal;
    if (dto.discount_amount !== undefined)
      row.discount_amount = dto.discount_amount;
    if (dto.tax_amount !== undefined) row.tax_amount = dto.tax_amount;
    if (dto.adjustment_amount !== undefined)
      row.adjustment_amount = dto.adjustment_amount;
    if (dto.total !== undefined) row.total_amount = dto.total;

    return row;
  }

  private toItemRow(item: CreatePurchaseReturnItemDto, returnId: string): Row {
    // description / unit / warehouse_* / batch_number have no column on
    // purchase_return_items — accepted by the DTO, not persisted.
    return {
      purchase_return_id: returnId,
      product_id: item.item_id ?? null,
      invoiced_qty: item.ordered_qty ?? 0,
      return_qty: item.return_qty ?? 0,
      rate: item.rate ?? 0,
      line_total: item.amount ?? 0,
      tax_id: item.tax_rate_id ?? null,
      tax_amount: item.tax_amount ?? 0,
      remarks: item.reason ?? null,
    };
  }

  private fromItemRow(
    row: Row,
    productNames: Map<string, string>,
    taxNames: Map<string, string>,
  ): Row {
    return {
      id: row.id,
      item_id: row.product_id,
      item_name: row.product_id ? (productNames.get(row.product_id) ?? "") : "",
      ordered_qty: Number(row.invoiced_qty ?? 0),
      return_qty: Number(row.return_qty ?? 0),
      rate: Number(row.rate ?? 0),
      amount: Number(row.line_total ?? 0),
      tax_rate_id: row.tax_id,
      tax_rate_name: row.tax_id ? (taxNames.get(row.tax_id) ?? null) : null,
      tax_amount: Number(row.tax_amount ?? 0),
      reason: row.remarks,
    };
  }

  private fromHeaderRow(row: Row, warehouseNames: Map<string, string>): Row {
    return {
      id: row.id,
      return_number: row.purchase_return_number ?? "",
      return_date: row.purchase_return_date,
      vendor_id: row.vendor_id,
      vendor_name: row.vendor?.display_name ?? null,
      bill_id: row.bill_id,
      bill_number: row.bill?.bill_number ?? null,
      warehouse_id: row.warehouse_id,
      warehouse_name: row.warehouse_id
        ? (warehouseNames.get(row.warehouse_id) ?? null)
        : null,
      status: row.status ?? "draft",
      notes: row.notes,
      reason: row.reason,
      subject: row.subject,
      reference_number: row.reference_number,
      subtotal: Number(row.subtotal ?? 0),
      discount_amount: Number(row.discount_amount ?? 0),
      tax_amount: Number(row.tax_amount ?? 0),
      adjustment_amount: Number(row.adjustment_amount ?? 0),
      total: Number(row.total_amount ?? 0),
      credit_status: row.credit_status,
      created_at: row.created_at,
      updated_at: row.updated_at,
      items: [],
    };
  }

  /**
   * Resolves product, tax and warehouse names for a set of rows.
   *
   * These three cannot be embedded: `purchase_return_items.product_id`,
   * `purchase_return_items.tax_id` and `purchase_returns.warehouse_id` have no
   * foreign keys, so PostgREST cannot traverse them. Batched into one query per
   * table rather than per row.
   */
  private async resolveNames(rows: Row[]) {
    const productIds = new Set<string>();
    const taxIds = new Set<string>();
    const warehouseIds = new Set<string>();

    for (const row of rows) {
      if (row.warehouse_id) warehouseIds.add(row.warehouse_id);
      for (const item of row.items ?? []) {
        if (item.product_id) productIds.add(item.product_id);
        if (item.tax_id) taxIds.add(item.tax_id);
      }
    }

    const productNames = new Map<string, string>();
    const taxNames = new Map<string, string>();
    const warehouseNames = new Map<string, string>();

    if (productIds.size > 0) {
      const { data } = await this.client
        .from("products")
        .select("id, product_name")
        .in("id", [...productIds]);
      for (const p of data ?? []) productNames.set(p.id, p.product_name);
    }

    if (taxIds.size > 0) {
      const { data } = await this.client
        .from("tax_rates")
        .select("id, tax_name")
        .in("id", [...taxIds]);
      for (const t of data ?? []) taxNames.set(t.id, t.tax_name);
    }

    if (warehouseIds.size > 0) {
      const { data } = await this.client
        .from("warehouses")
        .select("id, name")
        .in("id", [...warehouseIds]);
      for (const w of data ?? []) warehouseNames.set(w.id, w.name);
    }

    return { productNames, taxNames, warehouseNames };
  }

  private async present(rows: Row[]) {
    const { productNames, taxNames, warehouseNames } =
      await this.resolveNames(rows);

    return rows.map((row) => ({
      ...this.fromHeaderRow(row, warehouseNames),
      items: (row.items ?? []).map((item: Row) =>
        this.fromItemRow(item, productNames, taxNames),
      ),
    }));
  }

  /** vendor and bill are the only embeddable relations — both have FKs. */
  private static readonly SELECT =
    "*, items:purchase_return_items(*), vendor:vendors(id, display_name), bill:bills(id, bill_number)";

  // ---------------------------------------------------------------------------
  // Queries
  // ---------------------------------------------------------------------------

  async findAll(
    tenant: TenantContext,
    page = 1,
    limit = 100,
    search?: string,
    status?: string,
  ) {
    const safeLimit = limit > 0 ? limit : 100;
    const safePage = page > 0 ? page : 1;
    const from = (safePage - 1) * safeLimit;

    let query = this.client
      .from("purchase_returns")
      .select(PurchaseReturnsService.SELECT, { count: "exact" })
      .eq("entity_id", tenant.entityId);

    if (status && status.toLowerCase() !== "all") {
      query = query.eq("status", status);
    }
    if (search && search.trim()) {
      // Commas and parens are PostgREST `or()` grammar — a search term
      // containing them would be parsed as extra conditions rather than text.
      const term = search.trim().replace(/[,()]/g, " ");
      query = query.or(
        `purchase_return_number.ilike.%${term}%,reference_number.ilike.%${term}%`,
      );
    }

    const { data, error, count } = await query
      .order("created_at", { ascending: false })
      .range(from, from + safeLimit - 1);

    if (error) {
      throw new Error(`Failed to fetch purchase returns: ${error.message}`);
    }

    return {
      data: await this.present((data ?? []) as Row[]),
      meta: {
        total: count ?? 0,
        page: safePage,
        limit: safeLimit,
        totalPages: Math.ceil((count ?? 0) / safeLimit),
      },
    };
  }

  async findOne(id: string, tenant: TenantContext) {
    const { data, error } = await this.client
      .from("purchase_returns")
      .select(PurchaseReturnsService.SELECT)
      .eq("id", id)
      .eq("entity_id", tenant.entityId)
      .maybeSingle();

    if (error) {
      throw new Error(`Failed to fetch purchase return: ${error.message}`);
    }
    if (!data) {
      throw new NotFoundException(`Purchase return ${id} not found`);
    }

    const [presented] = await this.present([data as Row]);
    return presented;
  }

  // ---------------------------------------------------------------------------
  // Mutations
  // ---------------------------------------------------------------------------

  async create(dto: CreatePurchaseReturnDto, tenant: TenantContext) {
    // vendor_id and purchase_return_date are NOT NULL. Fail with a readable
    // message rather than surfacing a raw Postgres constraint violation.
    if (!dto.vendor_id) {
      throw new BadRequestException(
        "vendor_id is required to create a purchase return",
      );
    }

    const header = this.toHeaderRow(dto, tenant);
    header.purchase_return_number = await this.resolveCreateNumber(
      dto.return_number,
      tenant,
    );
    header.status = dto.status ?? "draft";
    header.purchase_return_date ??= new Date().toISOString().slice(0, 10);

    const { data, error } = await this.client
      .from("purchase_returns")
      .insert(header)
      .select("id")
      .single();

    if (error) {
      throw new Error(`Failed to create purchase return: ${error.message}`);
    }

    await this.replaceItems(data.id, dto.items);
    return this.findOne(data.id, tenant);
  }

  async update(
    id: string,
    dto: UpdatePurchaseReturnDto,
    tenant: TenantContext,
  ) {
    // Scope the update to the tenant before touching anything.
    await this.findOne(id, tenant);

    const header = this.toHeaderRow(dto, tenant);
    delete header.entity_id; // never reassign an existing row's tenant
    if (dto.return_number !== undefined && dto.return_number.trim()) {
      header.purchase_return_number = dto.return_number.trim();
    }
    header.updated_at = new Date().toISOString();

    const { error } = await this.client
      .from("purchase_returns")
      .update(header)
      .eq("id", id)
      .eq("entity_id", tenant.entityId);

    if (error) {
      throw new Error(`Failed to update purchase return: ${error.message}`);
    }

    // Items arrive as a complete set; absence means "leave them alone".
    if (dto.items !== undefined) {
      await this.replaceItems(id, dto.items);
    }

    return this.findOne(id, tenant);
  }

  async remove(id: string, tenant: TenantContext) {
    await this.findOne(id, tenant);

    // No ON DELETE CASCADE on purchase_return_items — clear children first.
    const { error: itemsError } = await this.client
      .from("purchase_return_items")
      .delete()
      .eq("purchase_return_id", id);

    if (itemsError) {
      throw new Error(
        `Failed to delete purchase return items: ${itemsError.message}`,
      );
    }

    const { error } = await this.client
      .from("purchase_returns")
      .delete()
      .eq("id", id)
      .eq("entity_id", tenant.entityId);

    if (error) {
      throw new Error(`Failed to delete purchase return: ${error.message}`);
    }

    return { success: true };
  }

  /**
   * Replaces the line set wholesale. The create form always submits every line,
   * so diffing would add failure modes without changing the outcome.
   */
  private async replaceItems(
    returnId: string,
    items: CreatePurchaseReturnItemDto[] | undefined,
  ) {
    const { error: deleteError } = await this.client
      .from("purchase_return_items")
      .delete()
      .eq("purchase_return_id", returnId);

    if (deleteError) {
      throw new Error(
        `Failed to replace purchase return items: ${deleteError.message}`,
      );
    }

    if (!items || items.length === 0) return;

    // A line with no product cannot satisfy the NOT NULL product_id column.
    const rows = items
      .filter((item) => item.item_id)
      .map((item) => this.toItemRow(item, returnId));

    if (rows.length === 0) return;

    const { error } = await this.client
      .from("purchase_return_items")
      .insert(rows);

    if (error) {
      throw new Error(
        `Failed to insert purchase return items: ${error.message}`,
      );
    }
  }
}
