import {
  Controller,
  Get,
  Post,
  Patch,
  Delete,
  Param,
  Body,
  Query,
} from "@nestjs/common";
import { Tenant } from "../../../../common/decorators/tenant.decorator";
import { TenantContext } from "../../../../common/middleware/tenant.middleware";
import { DeliveryChallansService } from "../services/delivery-challans.service";
import { CreateDeliveryChallanDto } from "../dto/create-delivery-challan.dto";

@Controller("sales/delivery-challans")
export class DeliveryChallansController {
  constructor(
    private readonly deliveryChallansService: DeliveryChallansService,
  ) {}

  @Get("next-number")
  async getNextNumber(
    @Tenant() tenant: TenantContext,
    @Query("prefix") prefix?: string,
  ) {
    return this.deliveryChallansService.getNextNumber(tenant, prefix);
  }

  @Get()
  async findAll(
    @Tenant() tenant: TenantContext,
    @Query("page") page?: string,
    @Query("limit") limit?: string,
    @Query("search") search?: string,
    @Query("status") status?: string,
  ) {
    const pageNum = page ? parseInt(page, 10) : 1;
    const limitNum = limit ? parseInt(limit, 10) : 100;
    return this.deliveryChallansService.findAll(
      tenant,
      pageNum,
      limitNum,
      search,
      status,
    );
  }

  @Get(":id")
  async findOne(@Param("id") id: string, @Tenant() tenant: TenantContext) {
    const challan = await this.deliveryChallansService.findOne(id, tenant);
    return { data: challan };
  }

  @Post()
  async create(
    @Body() dto: CreateDeliveryChallanDto,
    @Tenant() tenant: TenantContext,
  ) {
    const created = await this.deliveryChallansService.create(dto, tenant);
    return { data: created };
  }

  @Patch(":id/status")
  async updateStatus(
    @Param("id") id: string,
    @Body("status") status: string,
    @Tenant() tenant: TenantContext,
  ) {
    const updated = await this.deliveryChallansService.updateStatus(
      id,
      status,
      tenant,
    );
    return { data: updated };
  }

  @Delete(":id")
  async remove(@Param("id") id: string, @Tenant() tenant: TenantContext) {
    return this.deliveryChallansService.remove(id, tenant);
  }
}
