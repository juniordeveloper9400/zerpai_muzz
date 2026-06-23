# Dependency Changes

## Flutter Packages — No new packages added or removed.

No `pubspec.yaml` changes were made. All packages used by the procurement module were already present in the project:

| Package | Usage in this module |
|---|---|
| `flutter_riverpod` | `ConsumerStatefulWidget`, `StateNotifierProvider`, `ref.watch` |
| `go_router` | `context.go`, `context.goNamed`, `context.pop`, `GoRouterState.of()` |
| `lucide_icons` | All iconography |
| `supabase_flutter` | `Supabase.instance.client` direct queries |
| `flutter` SDK | Core widgets |

## Internal Imports Added

**`procurement_purchase_request_overview.dart`** added one internal import:
```dart
import 'package:zerpai_erp/shared/widgets/document/zerpai_document_view.dart';
```
This file already existed in the project — no new file was created.

**`purchase_request_report.dart`** uses two shared widgets:
```dart
import 'package:zerpai_erp/shared/widgets/tables/table_header_menu.dart';
import 'package:zerpai_erp/shared/widgets/tables/col_resize_handle.dart';
```
Both already exist in the project.

**`procurement_demand_pool_dialog.dart`** cross-imports from other modules:
```dart
import 'package:zerpai_erp/modules/inventory/models/warehouse_model.dart';
import 'package:zerpai_erp/modules/inventory/providers/warehouse_provider.dart';
import 'package:zerpai_erp/modules/auth/models/user_model.dart';
import 'package:zerpai_erp/modules/auth/providers/user_provider.dart';
import 'package:zerpai_erp/modules/items/items/controllers/items_controller.dart';
import 'package:zerpai_erp/modules/items/items/models/item_model.dart';
import 'package:zerpai_erp/modules/purchases/vendors/models/purchases_vendors_vendor_model.dart';
import 'package:zerpai_erp/modules/purchases/vendors/providers/vendor_provider.dart';
import 'package:zerpai_erp/modules/sales/customers/data/models/sales_customer_model.dart';
import 'package:zerpai_erp/modules/sales/sales_orders/data/models/sales_order_model.dart';
import 'package:zerpai_erp/modules/sales/sales_orders/controllers/sales_order_controller.dart';
import 'package:zerpai_erp/core/providers/entity_provider.dart'; // ⚠ unused — see PRECAUTIONS.md
```
All these files already exist in the project. No new packages required.

## No npm Package Changes

No backend work was done in this handoff.

## Compatibility

No version upgrades were made. All imports are compatible with existing `pubspec.yaml` constraints.
