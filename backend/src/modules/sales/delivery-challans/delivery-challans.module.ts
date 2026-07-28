import { Module } from "@nestjs/common";
import { SupabaseModule } from "../../supabase/supabase.module";
import { DeliveryChallansController } from "./controllers/delivery-challans.controller";
import { DeliveryChallansService } from "./services/delivery-challans.service";

@Module({
  imports: [SupabaseModule],
  controllers: [DeliveryChallansController],
  providers: [DeliveryChallansService],
  exports: [DeliveryChallansService],
})
export class DeliveryChallansModule {}
