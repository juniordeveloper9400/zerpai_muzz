import { Injectable, NotFoundException } from "@nestjs/common";
import { TenantContext } from "../../../../common/middleware/tenant.middleware";
import { SupabaseService } from "../../../supabase/supabase.service";
import {
  CreateDeliveryChallanAttachmentDto,
  CreateDeliveryChallanDto,
  CreateDeliveryChallanItemDto,
} from "../dto/create-delivery-challan.dto";

/// Header + line items for delivery challans, scoped to the tenant entity.
@Injectable()
export class DeliveryChallansService {
  constructor(private readonly supabaseService: SupabaseService) {}

  private escapeRegExp(value: string) {
    return value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  }

  /// Highest existing challan number for the prefix, + 1. Scoped to the tenant
  /// so two orgs don't collide on the same series.
  private async getNextChallanNumber(tenant: TenantContext, prefix = "DC-") {
    const safePrefix = prefix || "DC-";
    const regexPattern = `^${this.escapeRegExp(safePrefix)}[0-9]+$`;

    const { data, error } = await this.supabaseService
      .getClient()
      .from("delivery_challans")
      .select("challan_number")
      .eq("entity_id", tenant.entityId)
      .filter("challan_number", "match", regexPattern)
      .order("challan_number", { ascending: false })
      .limit(1000);

    if (error) {
      throw new Error(`Failed to generate challan number: ${error.message}`);
    }

    let maxNumber = 0;
    for (const row of data ?? []) {
      const match = (row.challan_number as string).match(/(\d+)$/);
      if (match) {
        const num = parseInt(match[1], 10);
        if (num > maxNumber) maxNumber = num;
      }
    }

    return {
      prefix: safePrefix,
      nextNumber: maxNumber + 1,
      formatted: `${safePrefix}${(maxNumber + 1).toString().padStart(5, "0")}`,
    };
  }

  async getNextNumber(tenant: TenantContext, prefix?: string) {
    return this.getNextChallanNumber(tenant, prefix ?? "DC-");
  }

  private async insertItems(
    challanId: string,
    items: CreateDeliveryChallanItemDto[],
  ) {
    if (!items?.length) return;

    const rows = items.map((item, index) => ({
      delivery_challan_id: challanId,
      line_no: item.line_no ?? index + 1,
      product_id: item.product_id,
      description: item.description ?? null,
      quantity: item.quantity ?? 0,
      foc_quantity: item.foc_quantity ?? 0,
      rate: item.rate ?? 0,
      discount_type: item.discount_type ?? "percentage",
      discount_value: item.discount_value ?? 0,
      discount_amount: item.discount_amount ?? 0,
      tax_id: item.tax_id ?? null,
      tax_percentage: item.tax_percentage ?? 0,
      taxable_amount: item.taxable_amount ?? 0,
      tax_amount: item.tax_amount ?? 0,
      line_total: item.line_total ?? 0,
      hsn_code: item.hsn_code ?? null,
      account_id: item.account_id ?? null,
      remarks: item.remarks ?? null,
    }));

    const { error } = await this.supabaseService
      .getClient()
      .from("delivery_challan_items")
      .insert(rows);

    if (error) {
      throw new Error(`Failed to insert delivery challan items: ${error.message}`);
    }
  }

  /// `uploaded_by` is an FK to users(id), but tenant.userId is not always one —
  /// in auth-disabled mode the middleware puts the org id there. Resolve it to
  /// a real user or null, otherwise the insert fails on the FK.
  private async resolveUploadedBy(tenant: TenantContext) {
    const userId = tenant.userId;
    if (!userId) return null;

    const { data } = await this.supabaseService
      .getClient()
      .from("users")
      .select("id")
      .eq("id", userId)
      .maybeSingle();

    return data?.id ?? null;
  }

  /// Files picked on the create form. They are uploaded to storage client-side
  /// first, so only the metadata lands here.
  private async insertAttachments(
    challanId: string,
    attachments: CreateDeliveryChallanAttachmentDto[] | undefined,
    tenant: TenantContext,
  ) {
    if (!attachments?.length) return;

    const uploadedBy = await this.resolveUploadedBy(tenant);

    const rows = attachments.map((file) => ({
      delivery_challan_id: challanId,
      file_name: file.file_name,
      original_file_name: file.original_file_name ?? file.file_name,
      file_path: file.file_path,
      file_type: file.file_type ?? null,
      file_size: file.file_size ?? null,
      uploaded_by: uploadedBy,
      remarks: file.remarks ?? null,
    }));

    const { error } = await this.supabaseService
      .getClient()
      .from("delivery_challan_attachments")
      .insert(rows);

    if (error) {
      throw new Error(
        `Failed to insert delivery challan attachments: ${error.message}`,
      );
    }
  }

  async findAll(
    tenant: TenantContext,
    page = 1,
    limit = 100,
    search?: string,
    status?: string,
  ) {
    const offset = (page - 1) * limit;

    let query = this.supabaseService
      .getClient()
      .from("delivery_challans")
      .select(
        "*, items:delivery_challan_items(*, product:products(id, product_name)), customer:customers(id, display_name, company_name), warehouse:warehouses(id, name), price_list:price_lists(id, name), attachments:delivery_challan_attachments(*)",
        { count: "exact" },
      )
      .eq("entity_id", tenant.entityId)
      .eq("is_deleted", false)
      .order("created_at", { ascending: false })
      .range(offset, offset + limit - 1);

    if (search) {
      query = query.or(
        `challan_number.ilike.%${search}%,reference_number.ilike.%${search}%`,
      );
    }
    if (status && status.toLowerCase() !== "all") {
      query = query.eq("status", status.toLowerCase());
    }

    const { data, error, count } = await query;
    if (error) {
      throw new Error(`Failed to fetch delivery challans: ${error.message}`);
    }

    return {
      data: data ?? [],
      meta: {
        total: count ?? 0,
        page,
        limit,
        totalPages: Math.ceil((count ?? 0) / limit),
      },
    };
  }

  async findOne(id: string, tenant: TenantContext) {
    const { data, error } = await this.supabaseService
      .getClient()
      .from("delivery_challans")
      .select(
        "*, items:delivery_challan_items(*, product:products(id, product_name)), customer:customers(id, display_name, company_name), warehouse:warehouses(id, name), price_list:price_lists(id, name), attachments:delivery_challan_attachments(*)",
      )
      .eq("id", id)
      .eq("entity_id", tenant.entityId)
      .single();

    if (error) throw new NotFoundException(`Delivery Challan ${id} not found`);
    return data;
  }

  async create(dto: CreateDeliveryChallanDto, tenant: TenantContext) {
    const { items, attachments, ...header } = dto;

    const { data: created, error } = await this.supabaseService
      .getClient()
      .from("delivery_challans")
      .insert([{ ...header, entity_id: tenant.entityId }])
      .select()
      .single();

    if (error) {
      throw new Error(`Failed to create delivery challan: ${error.message}`);
    }

    try {
      await this.insertItems(created.id, items);
      await this.insertAttachments(created.id, attachments, tenant);
    } catch (e) {
      // Without a transaction the header would otherwise survive as an empty
      // challan; drop it (and anything already written) so a failed save leaves
      // nothing behind.
      const client = this.supabaseService.getClient();
      await client
        .from("delivery_challan_attachments")
        .delete()
        .eq("delivery_challan_id", created.id);
      await client
        .from("delivery_challan_items")
        .delete()
        .eq("delivery_challan_id", created.id);
      await client.from("delivery_challans").delete().eq("id", created.id);
      throw e;
    }

    return this.findOne(created.id, tenant);
  }

  /// Soft delete — the row is kept for audit and filtered out of listings.
  async remove(id: string, tenant: TenantContext) {
    await this.findOne(id, tenant);

    const { error } = await this.supabaseService
      .getClient()
      .from("delivery_challans")
      .update({ is_deleted: true, updated_at: new Date().toISOString() })
      .eq("id", id)
      .eq("entity_id", tenant.entityId);

    if (error) {
      throw new Error(`Failed to delete delivery challan: ${error.message}`);
    }

    return { success: true };
  }

  async updateStatus(id: string, status: string, tenant: TenantContext) {
    await this.findOne(id, tenant);

    const { error } = await this.supabaseService
      .getClient()
      .from("delivery_challans")
      .update({ status, updated_at: new Date().toISOString() })
      .eq("id", id)
      .eq("entity_id", tenant.entityId);

    if (error) {
      throw new Error(`Failed to update delivery challan: ${error.message}`);
    }

    return this.findOne(id, tenant);
  }
}
