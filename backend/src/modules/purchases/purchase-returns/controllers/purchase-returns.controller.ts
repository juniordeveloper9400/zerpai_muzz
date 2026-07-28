import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Put,
  Query,
} from "@nestjs/common";
import { Tenant } from "../../../../common/decorators/tenant.decorator";
import { TenantContext } from "../../../../common/middleware/tenant.middleware";
import { PurchaseReturnsService } from "../services/purchase-returns.service";
import { CreatePurchaseReturnDto } from "../dto/create-purchase-return.dto";
import { UpdatePurchaseReturnDto } from "../dto/update-purchase-return.dto";

@Controller("purchase-returns")
export class PurchaseReturnsController {
  constructor(
    private readonly purchaseReturnsService: PurchaseReturnsService,
  ) {}

  @Post()
  create(
    @Tenant() tenant: TenantContext,
    @Body() createDto: CreatePurchaseReturnDto,
  ) {
    return this.purchaseReturnsService.create(createDto, tenant);
  }

  @Get()
  findAll(
    @Tenant() tenant: TenantContext,
    @Query("page") page?: number,
    @Query("limit") limit?: number,
    @Query("search") search?: string,
    @Query("status") status?: string,
  ) {
    return this.purchaseReturnsService.findAll(
      tenant,
      page ? +page : 1,
      limit ? +limit : 100,
      search,
      status,
    );
  }

  // Declared before ":id" so the literal path is not swallowed by the param route.
  @Get("next-number")
  getNextNumber(
    @Tenant() tenant: TenantContext,
    @Query("prefix") prefix?: string,
  ) {
    return this.purchaseReturnsService.getNextNumber(tenant, prefix);
  }

  @Get(":id")
  findOne(@Tenant() tenant: TenantContext, @Param("id") id: string) {
    return this.purchaseReturnsService.findOne(id, tenant);
  }

  /** The Flutter repository issues PUT; PATCH is accepted for parity with siblings. */
  @Put(":id")
  replace(
    @Tenant() tenant: TenantContext,
    @Param("id") id: string,
    @Body() updateDto: UpdatePurchaseReturnDto,
  ) {
    return this.purchaseReturnsService.update(id, updateDto, tenant);
  }

  @Patch(":id")
  update(
    @Tenant() tenant: TenantContext,
    @Param("id") id: string,
    @Body() updateDto: UpdatePurchaseReturnDto,
  ) {
    return this.purchaseReturnsService.update(id, updateDto, tenant);
  }

  @Delete(":id")
  remove(@Tenant() tenant: TenantContext, @Param("id") id: string) {
    return this.purchaseReturnsService.remove(id, tenant);
  }
}
