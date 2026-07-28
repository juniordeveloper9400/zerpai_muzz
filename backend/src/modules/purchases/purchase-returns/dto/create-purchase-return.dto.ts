import { Type } from "class-transformer";
import {
  IsArray,
  IsNumber,
  IsOptional,
  IsString,
  IsUUID,
  ValidateNested,
} from "class-validator";

/**
 * Wire shape for a purchase return line.
 *
 * Field names mirror the Flutter `PurchaseReturnItem.toJson()` contract, which
 * does not match the `purchase_return_items` columns one-for-one. The service
 * owns the translation; see `toItemRow` there.
 *
 * `description`, `unit`, `warehouse_id`, `warehouse_name` and `batch_number`
 * are accepted so existing clients validate, but there are no columns for them
 * on `purchase_return_items` — they are display-only and not persisted.
 */
export class CreatePurchaseReturnItemDto {
  @IsUUID()
  @IsOptional()
  id?: string;

  /** → `product_id` */
  @IsUUID()
  @IsOptional()
  item_id?: string;

  /** Display echo of the product name; resolved from `products` on read. */
  @IsString()
  @IsOptional()
  item_name?: string;

  @IsString()
  @IsOptional()
  description?: string;

  @IsString()
  @IsOptional()
  unit?: string;

  /** → `invoiced_qty` */
  @IsNumber()
  @IsOptional()
  ordered_qty?: number;

  @IsNumber()
  @IsOptional()
  return_qty?: number;

  @IsNumber()
  @IsOptional()
  rate?: number;

  /** → `line_total` */
  @IsNumber()
  @IsOptional()
  amount?: number;

  /** → `tax_id` */
  @IsUUID()
  @IsOptional()
  tax_rate_id?: string;

  @IsString()
  @IsOptional()
  tax_rate_name?: string;

  @IsNumber()
  @IsOptional()
  tax_amount?: number;

  @IsString()
  @IsOptional()
  warehouse_id?: string;

  @IsString()
  @IsOptional()
  warehouse_name?: string;

  @IsString()
  @IsOptional()
  batch_number?: string;

  /** → `remarks` */
  @IsString()
  @IsOptional()
  reason?: string;
}

/**
 * Wire shape for a purchase return header, mirroring Flutter
 * `PurchaseReturn.toJson()`.
 *
 * `purchase_order_*` and `purchase_receive_*` have no columns on
 * `purchase_returns` — accepted for compatibility, never persisted.
 */
export class CreatePurchaseReturnDto {
  @IsUUID()
  @IsOptional()
  id?: string;

  /** → `purchase_return_number`. Generated when blank. */
  @IsString()
  @IsOptional()
  return_number?: string;

  /** → `purchase_return_date` */
  @IsString()
  @IsOptional()
  return_date?: string;

  @IsUUID()
  @IsOptional()
  vendor_id?: string;

  @IsString()
  @IsOptional()
  vendor_name?: string;

  @IsString()
  @IsOptional()
  purchase_order_id?: string;

  @IsString()
  @IsOptional()
  purchase_order_number?: string;

  @IsString()
  @IsOptional()
  purchase_receive_id?: string;

  @IsString()
  @IsOptional()
  purchase_receive_number?: string;

  @IsUUID()
  @IsOptional()
  bill_id?: string;

  @IsString()
  @IsOptional()
  bill_number?: string;

  @IsUUID()
  @IsOptional()
  warehouse_id?: string;

  @IsString()
  @IsOptional()
  warehouse_name?: string;

  @IsString()
  @IsOptional()
  status?: string;

  @IsString()
  @IsOptional()
  notes?: string;

  @IsString()
  @IsOptional()
  reason?: string;

  @IsString()
  @IsOptional()
  subject?: string;

  @IsString()
  @IsOptional()
  reference_number?: string;

  @IsNumber()
  @IsOptional()
  subtotal?: number;

  @IsNumber()
  @IsOptional()
  discount_amount?: number;

  @IsNumber()
  @IsOptional()
  tax_amount?: number;

  @IsNumber()
  @IsOptional()
  adjustment_amount?: number;

  /** → `total_amount` */
  @IsNumber()
  @IsOptional()
  total?: number;

  @IsArray()
  @IsOptional()
  @ValidateNested({ each: true })
  @Type(() => CreatePurchaseReturnItemDto)
  items?: CreatePurchaseReturnItemDto[];
}
