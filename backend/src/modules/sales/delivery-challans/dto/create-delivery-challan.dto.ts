import {
  IsString,
  IsDateString,
  IsOptional,
  IsUUID,
  ValidateNested,
  IsNumber,
  ArrayMinSize,
  IsIn,
} from "class-validator";
import { Type } from "class-transformer";

export class CreateDeliveryChallanItemDto {
  @IsUUID()
  product_id: string;

  @IsNumber()
  @IsOptional()
  line_no?: number;

  @IsString()
  @IsOptional()
  description?: string;

  @IsNumber()
  quantity: number;

  @IsNumber()
  @IsOptional()
  foc_quantity?: number;

  @IsNumber()
  rate: number;

  @IsIn(["percentage", "amount"])
  @IsOptional()
  discount_type?: string;

  @IsNumber()
  @IsOptional()
  discount_value?: number;

  @IsNumber()
  @IsOptional()
  discount_amount?: number;

  @IsUUID()
  @IsOptional()
  tax_id?: string;

  @IsNumber()
  @IsOptional()
  tax_percentage?: number;

  @IsNumber()
  @IsOptional()
  taxable_amount?: number;

  @IsNumber()
  @IsOptional()
  tax_amount?: number;

  @IsNumber()
  @IsOptional()
  line_total?: number;

  @IsString()
  @IsOptional()
  hsn_code?: string;

  @IsUUID()
  @IsOptional()
  account_id?: string;

  @IsString()
  @IsOptional()
  remarks?: string;
}

/// A file already uploaded to storage; [file_path] is the returned URL.
export class CreateDeliveryChallanAttachmentDto {
  @IsString()
  file_name: string;

  @IsString()
  @IsOptional()
  original_file_name?: string;

  @IsString()
  file_path: string;

  @IsString()
  @IsOptional()
  file_type?: string;

  @IsNumber()
  @IsOptional()
  file_size?: number;

  @IsString()
  @IsOptional()
  remarks?: string;
}

export class CreateDeliveryChallanDto {
  @IsUUID()
  customer_id: string;

  @IsUUID()
  warehouse_id: string;

  @IsUUID()
  @IsOptional()
  transaction_series_id?: string;

  @IsString()
  challan_number: string;

  @IsString()
  @IsOptional()
  reference_number?: string;

  @IsDateString()
  challan_date: string;

  @IsString()
  challan_type: string;

  @IsUUID()
  @IsOptional()
  price_list_id?: string;

  @IsString()
  @IsOptional()
  place_of_supply?: string;

  @IsString()
  @IsOptional()
  customer_notes?: string;

  @IsString()
  @IsOptional()
  terms_conditions?: string;

  @IsNumber()
  @IsOptional()
  subtotal?: number;

  @IsNumber()
  @IsOptional()
  tax_total?: number;

  @IsNumber()
  @IsOptional()
  adjustment_amount?: number;

  @IsNumber()
  @IsOptional()
  round_off?: number;

  @IsNumber()
  @IsOptional()
  grand_total?: number;

  // Must match the delivery_challans_status_check constraint.
  @IsIn([
    "draft",
    "approved",
    "dispatched",
    "delivered",
    "partially_invoiced",
    "invoiced",
    "returned",
    "cancelled",
    "void",
  ])
  @IsOptional()
  status?: string;

  @ValidateNested({ each: true })
  @Type(() => CreateDeliveryChallanItemDto)
  @ArrayMinSize(1)
  items: CreateDeliveryChallanItemDto[];

  @ValidateNested({ each: true })
  @Type(() => CreateDeliveryChallanAttachmentDto)
  @IsOptional()
  attachments?: CreateDeliveryChallanAttachmentDto[];
}
