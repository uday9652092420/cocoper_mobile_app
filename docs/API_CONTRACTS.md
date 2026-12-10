# Verified backend contract map

Paths below are relative to the configured /api base URL. These mappings come from the supplied TypeScript source, not observations of a deployed UAT server.

## Authentication and scope

- POST /auth/login: {email, password, client: "mobile"}. The email input also accepts the username value supported by the server.
- Response: token, expiresAt (epoch seconds), and user containing id, username, full_name, role, is_super_admin, organization_id, and Boolean mobile_app_login and mobile_app_labour_attendance fields.
- Header: Authorization: Bearer <token>. No refresh endpoint exists.
- GET /mobile/bootstrap uses Bearer only; response includes organization, branches and default_branch_id.
- Bootstrap's authenticated `user` also contains the Boolean
  `mobile_app_login` and `mobile_app_labour_attendance` permission fields.
- POST /auth/logout revokes the current session; local credentials are cleared even if the network fails.
- Scoped requests send x-organization-id and, if selected, x-branch-id. This does not imply every server module filters by branch.
- Super-admin bootstrap is incompatible with the mobile endpoint in the supplied code. The verified /organizations and /branches reads are used to select scope instead.
- Profile: GET /profile/me, PUT /profile/me with full_name, email, mobile_no, profile_picture, and PUT /profile/password with old_password/new_password.

Flutter reads the Boolean `mobile_app_login` and
`mobile_app_labour_attendance` fields from `response.user`. Both fields must be
present and Boolean in both the login and `/mobile/bootstrap` responses.
`mobile_app_login: true` grants the normal Cocoper dashboard and modules;
`mobile_app_labour_attendance: true` independently grants Labour Attendance.
When both are true, the normal dashboard is the initial destination and both
areas remain available. When only attendance is enabled, the user is routed
directly to Labour Attendance and cannot open normal modules. When both are
false, mobile access is denied. Missing, null, non-Boolean, or disagreeing
permissions do not establish a mobile session. Session restoration fetches
`/mobile/bootstrap` to verify current permissions before selecting a
destination.

Employee attendance API (backend source contract):

- The authenticated organization user must be explicitly linked to one active
  labour master record in COPPER Web **User Master**. The mobile client never
  creates or guesses labour records. If the link is absent, the API returns
  `LABOUR_LINK_REQUIRED` and mobile attendance actions remain unavailable.

- GET `/mobile/labour-attendance/today` with `Authorization: Bearer <token>`,
  `x-organization-id`, and assigned `x-branch-id`. Returns the authoritative
  organization-timezone attendance date, authenticated employee details,
  current attendance/status, server timestamp, and `branch_geofence`
  (`enabled`, `latitude`, `longitude`, `radius_meters`). Mobile uses this
  server date, not the device date, to determine today's attendance. The
  canonical employee shape is an object with `id` and `full_name`. Flutter
  also accepts a one-row employee array, or an omitted/null/display-string
  employee descriptor for an authenticated response. In those cases it binds
  the state to the current signed-in user ID and saved profile name; any
  attendance record and organization/branch scope must still match the signed-in
  session. `business_date` is accepted as the server attendance-date field,
  and `server_timestamp` is optional for this read-only state response. Other
  non-object employee types and multi-row arrays are rejected.
  `branch_geofence` remains mandatory before attendance state is considered
  verified or any punch action is enabled.
  When geofencing is enabled, Flutter obtains a current device location when
  the attendance dashboard loads or resumes and displays whether it is within
  the configured radius. This pre-check is informational; every punch obtains
  a fresh fix and the backend remains authoritative for geofence enforcement.
- Authenticated UAT verification on 2026-10-24 returned HTTP 200
  (`application/json; charset=utf-8`) with `data` keys `branch_id`,
  `business_date`, `status`, and `attendance` (`null`). It omitted
  `branch_geofence`; bootstrap also omitted `user.organization_id` while
  returning `organization.id`. Flutter now restores organization scope from
  `organization.id` and tolerates the documented today-state field variants,
  but the missing branch geofence remains a backend response blocker. The API
  must return `branch_geofence` for the selected authorized branch; bootstrap
  branch objects contain only identity/status fields, not geofence settings.
  Do not enable punches or substitute local/hardcoded coordinates until the
  attendance API returns the verified branch geofence.
- A 404 from this route means the deployed backend is older than this API
  contract. Deploy the backend route and apply `db/branch_geofencing.sql`
  before enabling mobile attendance; the app intentionally keeps punch actions
  unavailable until it can verify today's state and the assigned branch fence.
- GET `/mobile/labour-attendance` retrieves attendance history.
- POST `/mobile/labour-attendance/check-in` uses the same headers. With
  geofencing disabled, send `{}`. When enabled, send `latitude`, `longitude`,
  `accuracy_meters`, and ISO-8601 `captured_at`. The backend resolves the
  authenticated user and branch, requires a fix no older than two minutes
  with accuracy no worse than 50 meters, verifies the coordinates against
  the configured branch radius, and rejects duplicate daily check-ins.
- PATCH `/mobile/labour-attendance/:id/checkout` sends the same location
  fields when that branch has geofencing enabled. The server verifies the
  record's user, organization, and branch before checking its location; open
  records from a previous organization-local date can still be closed. POST
  `/mobile/labour-attendance/check-out` also remains available for the current
  day's record and applies the same location validation.
- Branch Master administrators configure geofencing per branch. It is
  disabled by default to preserve existing behavior; enabled fences require
  latitude/longitude and a radius from 10 to 5000 meters (default 100 meters).
  Apply `db/branch_geofencing.sql` before deploying the updated backend.
- When enabled, the server performs the authoritative distance check and
  stores submitted coordinates and accuracy for check-in/check-out audit.
  Device-reported GPS is not proof against a rooted device or GPS spoofing;
  use managed-device attestation if that threat is in scope.
- Attendance routes enforce the explicit `mobile-app.labour-attendance`
  permission, including owner-role accounts. Punch operations use
  transaction-scoped per-user locking and server-generated timestamps.

These operations reuse `mobile_labour_attendance`; this is distinct from the
labour-payment table. The backend Labour Attendance repository merges mobile
rows into its listing as `Temporary` records, with no `labour_id`. No user to
master-labour mapping was verified. COPPER Web renders mobile-sourced rows
in the Labour Attendance module but does not establish a master-labour
association. The live database and deployed API have not been exercised. The
`/labour-attendance` transaction
routes remain for labour payment records and reports, not employee punches.

COPPER Web currently builds Profit & Loss totals in
`src/pages/reports/ProfitLossStatementPage.tsx`; the backend does not expose a
full-statement aggregate. Its existing API data sources are:

- `GET /direct-sales` (`sales.read`), returning sales with `invoiceDate`,
  `invoiceTotal`, `organizationId`, and `lines`.
- `GET /purchase-invoices` (`purchase-invoice.read`), returning invoices with
  `invoiceDate`, `grandTotal`, `organizationId`, and `lines`.
- `GET /cash-bank-expenses` (`cash-bank-expense.read`), returning
  `{success:true,data:[...]}` entries with `date`, `transactionType`, `amount`,
  `approved`, and `organizationId`.
- `GET /profit-loss/stock-snapshot?fromDate=YYYY-MM-DD&toDate=YYYY-MM-DD`
  (`profit-loss.read`), returning
  `{success:true,data:{openingUnits,openingAmount,closingUnits,closingAmount}}`.

The stock snapshot endpoint requires a valid Bearer token and ISO date
parameters. It resolves organization scope from `x-organization-id`, falling
back to the token organization, and its SQL sums per-branch stock ledgers for
that organization. It does not accept or apply a branch filter. The Web report
also filters only by organization, not branch: it includes sales and purchase
invoices in the inclusive date range, and only approved cash/bank entries in
that range. Sales/purchase movement units use `actualQuantity`, then
`quantityTons`, then `quantity`. COGS is opening stock + purchases − closing
stock; gross profit is sales − COGS; net profit is gross profit + other income
− expenses. The mobile report mirrors these existing Web rules and consumes
the backend-calculated stock values; it must describe its totals as all-branch
totals.

There is no verified branch-specific P&L filter, full-statement response, or
server-side Excel/PDF/print endpoint. A branch-specific report requires an
explicit backend and Web contract that applies the same branch to sales,
purchase invoices, cash/bank entries, and stock snapshot. Do not infer support
from `x-branch-id`; the current snapshot SQL does not read that header.

HTTP 401 on an authenticated request clears the session. HTTP 403 retains the exact server message; a permission message disables that module action for the current session. The API layer handles wrapped {success,data}, bare arrays/objects and ad-hoc auth/bootstrap responses. Global, local and 404 errors retain their message. No guessed server pagination parameters are sent.

## Transactions

| Module | Read/create/update | Approval | Delete |
| --- | --- | --- | --- |
| Purchase Order | GET/POST /purchase-orders; PUT /purchase-orders/:id | PUT same resource with full verified payload and status=Approved | DELETE /purchase-orders/:id |
| Purchase Invoice | GET/POST /purchase-invoices; PUT /purchase-invoices/:id | PUT same resource with status=Approved | DELETE /purchase-invoices/:id |
| Sales | GET/POST /direct-sales; PUT /direct-sales/:id | POST /direct-sales/:id/approve | DELETE /direct-sales/:id |
| Loading & Dispatch | GET/POST /loading-dispatch; GET /loading-dispatch/next-number; update is POST with body id | PATCH /loading-dispatch/:id/status {status, dispatchDate} | DELETE /loading-dispatch/:id |
| Customer Receipt | GET/POST /customer-receipts; PUT /customer-receipts/:id | POST /customer-receipts/:id/approve | DELETE /customer-receipts/:id |
| Supplier Payment | GET/POST /supplier-payments; PUT /supplier-payments/:id | POST /supplier-payments/:id/approve | DELETE /supplier-payments/:id |
| Labour Payment | GET /labour-attendance; POST {records:[...]}; PUT /labour-attendance/:id | PATCH /labour-attendance/group/:groupId/status {status} | DELETE /labour-attendance/group/:groupId |
| Cash & Bank Expenses (P&L read only in mobile) | GET/POST /cash-bank-expenses; PUT /cash-bank-expenses/:id | POST /cash-bank-expenses/:id/approve | DELETE /cash-bank-expenses/:id |
| Journal Entries and Petty Cash | GET/POST /finance/journals; GET/PUT /finance/journals/:id | POST /finance/journals/:id/post; POST /finance/journals/:id/reverse | Not available; the current backend has no journal DELETE route |
| Bag Purchase | GET/POST /bag-purchases; GET/PUT /bag-purchases/:id | Not verified | DELETE /bag-purchases/:id |

Journal Entries and Petty Cash use the same Finance journal API; there is no
separate petty-cash resource. The Journal Entry register omits `sourceType` to
show vouchers from all finance transaction modules; Petty Cash filters with
`sourceType=petty-cash`. Either list may include `branchId`. Create/update bodies
use `journalType`, `date` (`YYYY-MM-DD`),
`branchId`, optional `reference` and `description`, and `lines`. Each line
contains `accountId`, `debit`, `credit`, and optional `branchId` and
`narration`, `costCenter`, and tax fields. The mobile form never edits or sends
a voucher number; it displays the server-generated number returned by create.
Draft lines must have at least two rows and each row must contain
exactly one non-zero debit or credit; the backend requires equal, positive
debit/credit totals before posting. The backend accepts up to four decimal
places.

Petty Cash sends `journalType: "petty-cash"` and uses debit lines for expense
accounts plus one balancing credit line for a selected Cash-type ledger
account. The app loads authorized branches from `/mobile/bootstrap`, active
chart accounts from `/finance/accounts`, and registered cash ledger mappings
from `/finance/bank-accounts`. Tax categories are loaded from
`/finance/tax-categories`; category, taxable amount, and tax amount are editable
and saved with each line. The form shows the authenticated organization as a
read-only Business unit and creates entries as Draft. Supplier IDs are not
accepted by the journal API. The bank-account endpoint also requires
`bank-cash-accounts.read`; a cash record must be active and linked to an active
Assets/Account ledger before it can be selected.

Responses use `{success, data}` for Finance routes. Access requires
`finance-transactions.read/create/edit/post`; reversals require
`finance-transactions.approve`. The mobile app only offers edit for Draft
entries, post for Draft entries, and reverse for Posted entries. It does not
offer deletion because the current backend has no journal DELETE route.

Finance forms search active accounts, show live debit/credit/difference totals,
retain supported cost-center and tax fields during edits, and validate balanced
amounts before saving. The current finance journal contract does not persist
supplier IDs, hierarchical cost-center allocations, fiscal-year IDs, or
workflow statuses; the mobile form does not claim to save those values.
Maker/Approver workflow actions are not implemented in the mobile client.
Budget-limit posting conflicts are shown for explicit confirmation and retried
only with `confirmBudgetExceeded: true`. Reversal results display the original
and reversal voucher/status values returned by the API. Journal details can be
shared as text, and list CSV export remains available.

The journal-list contract accepts optional `sourceType` and `branchId` filters
and returns at most 500 records. Omitting `sourceType` returns the full Journal
Entry register. Mobile search (including voucher, branch, description, and
line-account text), status, branch, and date-range filters are applied locally.
Results are paginated 15 per page, and CSV sharing exports all filtered rows
rather than only the current page. Do not send unsupported search, status,
date-range, or pagination parameters to the API.

The checked-out Cocoper backend worktree does not contain the Finance
router/controller/schema implementation. Finance client behavior is aligned to
the supplied `/api/finance` contract but cannot be independently verified
against backend source in this workspace.

The inspected Cocoper web source contains a Cash & Bank Expenses page, but no
Journal Entries or Petty Cash pages and no `/finance/journals`,
`/finance/accounts`, or `/finance/bank-accounts` routes. The mobile finance
screens follow the documented Finance contract above; their end-to-end API
behavior requires a server that implements that contract and was not verified
against the checked-in web backend. Cash & Bank Expenses is not a substitute
for double-entry Petty Cash.

Purchase Order to Sales Order conversion uses the authenticated `POST
/sales-orders` route and its source relationship, duplicate handling, and
transactional behavior are verified in the backend code. The request sends a
JWT and `x-organization-id`; organization scope is resolved by the backend,
not trusted from the body. Mobile conversion checks that the source PO belongs
to that organization, is approved, and has a branch assigned to the user when
branch-scoped. The JSON body contains `soNumber`, `date`, optional `customerId`,
`remarks`, `status` (normally `Draft`), `mode`, `sourcePoId` (the
`purchase_orders.id`; `sourcePOId` is also accepted), optional `branchId`,
`poNumber`, and `lines`.
Each line contains `itemId`, `quantity`, `discount`, optional
`piecesPercentage` and `pieces`, `actualQuantity`, `saleCost`, `saleAmount`,
and `amount`. The backend takes authoritative PO number and branch from the
locked source PO; request `branchId` is not the relationship key.
For Flutter conversion, `saleCost` is the separately entered Sale Price; it is
not copied from the Purchase Order's `purchaseCost`. No authoritative Web
selling-price source or calculation was available in the supplied mobile
workspace. The mobile form leaves Sale Price blank and blocks submission until
a verified selling price is entered.

Successful conversion returns HTTP 201 and the Sales Order row directly as
JSON, including `id`, `soNumber`, `organizationId`, `branchId`, `customerId`,
`date`, `remarks`, `sourcePOId`, `poNumber`, `mode`, `status`,
`totalAmount`, and persisted `lines`. A duplicate returns HTTP 409 with
`{status:"error", code:"PURCHASE_ORDER_ALREADY_CONVERTED", message, details}`
and `details.salesOrder` when the existing order belongs to the requesting
organization. On confirmed creation, Flutter navigates to Saved Sales Orders,
which refreshes from `GET /sales-orders`; a duplicate response offers to open
the existing Sales Order instead of retrying.
After a successful but unconfirmed conversion, Flutter preserves a retry lock
across app restarts until a refreshed Sales Order list confirms the PO-to-SO
link. An existing-order response also blocks another create and exposes the
linked Sales Order ID for navigation.

`GET /sales-orders` returns the raw Sales Order array filtered by the
`x-organization-id` header when present; `GET /sales-orders/:id` currently
queries only by ID in the checked-in backend and does not apply organization
scope. The backend `PUT /sales-orders/:id` accepts the Sales Order update
DTO, including `status: "Approved"`, and returns the updated row; mobile
approval reuses this route with the edited header/line payload and
`status: "Approved"`. Mobile update and approval requests preserve the order's
persisted `organizationId` and `branchId` in the PUT body when present, rather
than substituting the currently selected scope. The checked-in COCOPER
backend DTO accepts `organizationId` but does not declare or return
`branchId`; its update repository does not validate organization/branch IDs or
update organization scope. The reported “organization or branch identifier
is invalid” response is not present in this checked-in backend source, so its
deployed validation contract still needs confirmation. The checked-in backend
source currently has no
Sales Order route permission middleware or Draft-only update/delete checks.
Its permission catalog contains `transactions.sales`, but not the granular
`sales-order.edit`, `sales-order.approve`, or `sales-order.delete` codes. Mobile
Sales Order action gating accepts the established `transactions.sales`
permission as a fallback to the granular action codes. When no Sales Order
action codes are configured for an authenticated main-app user, Draft Edit
and Delete remain available instead of hiding the actions due to the absent
granular catalog entries. Approval still requires its specific approval or
Sales transaction permission. Server-side authorization and transition
enforcement must be added and deployed before approval or deletion can be
considered secure.
The Web Sales Orders page consumes this list, while Purchase Order
list/detail return the related Sales Order through the same
`sales_orders.source_po_id` relationship. The Flutter Edit screen continues to
refresh the list and resolves the selected order by ID; it edits supported
basic fields and lines only for the verified `tonage` and `lessing` calculation
modes. Pieces-percentage and unknown modes preserve their existing values and
keep line editing disabled. Approved and unrecognized statuses are read-only.
The mobile editor requires `sales-order.edit` for updates, with the established
`transactions.sales` permission as a fallback. Approval requires
`sales-order.approve` or `transactions.sales`. If no Sales Order action
permissions are configured, Draft Edit and Delete stay available to
authenticated main-app users; a configured action permission set still gates
each action independently.
Approval is confirmed through a refreshed backend detail before the local
list status changes. Deletion confirms the latest backend status is Draft
before using the existing `DELETE /sales-orders/:id` endpoint and refreshing
the list.
Approved and unknown statuses remain View-only. The backend currently lacks
status and module-permission enforcement for DELETE, so mobile checks do not
replace the required server-side authorization. The View screen also refreshes
the list and resolves the selected order by ID.

Bag Purchase contract verified from the supplied TypeScript source: the list
accepts optional `organizationId` and `branchId` query parameters and can be
searched locally by purchase number, supplier name/code/ID, and remarks.
Create and update send `purchase_date` (`YYYY-MM-DD`), `supplier_id`,
`remarks`, `organization_id`, `branch_id`, and the complete `lines` array
(`gunny_bag_id`, `quantity`, `rate`). The server generates the purchase number
and authoritative amounts/totals. Supplier, branch, and gunny-bag selectors
use the existing GET `/suppliers`, `/branches`, and `/gunny-bags` lookups;
gunny-bag rates use `rate_per_bag`. These three selectors are organization-level
master data and are requested without a branch header, matching the working
Direct Sales lookups. Gunny bag entries are read from `id`/`_id`, `bag_type_id`,
`bag_id`, `bag_name`, `bag_code`, and `rate_per_bag`; a successful but empty list
is reported separately from a failed request. There is no verified pagination,
sorting, or status-filter contract. Quantity must be greater than zero and rate
must be nonnegative; no discount, tax, or Bharthi is submitted.

The live UAT list endpoint was re-checked against the web client: the web sends
only the organization and auth headers, while the backend additionally narrows
the list when `branchId` or `x-branch-id` is present. A branch that holds no bag
purchases (including a stale or unknown branch ID) is answered with HTTP 200 and
`{"success": true, "data": []}`, which cannot be told apart from an empty
organization. The mobile saved list therefore stays organization-scoped, like the
web client, so existing purchases are never hidden by the session branch;
create, update, and delete still send the session branch.

The supplied backend source has no route-level authentication/permission
middleware for Bag Purchase, and its single-record read/update/delete handlers
do not enforce organization/branch ownership. Client scope headers and query
parameters are sent but do not resolve that backend authorization gap. Do not
treat the client UI as a security boundary; the backend must be secured before
these operations are exposed to users who should not have unrestricted access.

The client conservatively disables edits/deletes on approved/completed entries. Source=mobile labour rows are view-only in the payment screen because their IDs do not identify editable web payment records. Group-less legacy records cannot be group-approved without server correction.

## Payload highlights

- PO: poNumber, organizationId, supplierId, branchId, warehouseId, date, remarks, status, purchaseOrderInvoiceStatus, mode, lines. Each line retains quantity, discount, piecesPercentage, pieces, baseCost, actualQuantity, purchaseCost, purchaseAmount, amount and rate.
- PI: invoiceNo, supplierId, branchId, purchaseOrderId, invoiceDate, mode, loadingCost, marketCess, bagsAndSticks, freight, grandTotal, outstandingAmount, status, supplierPaymentReceiptStatus and lines. PI line quantity is quantityTons.
- Sales: directSaleNo, salesOrderNo, customerId, branchId, invoiceDate, mode, invoiceTotal, charges, lines and gunnyBags. Sales line price/amount are salesPrice/salesAmount. Bag lines include bagTypeId, bharthiTypeId, bagBharthi, quantity, rate and amount. Blank directSaleNo lets the server allocate its number. The Direct Sales form reads organization-scoped orders from `GET /sales-orders`, filters by customer ID, fetches the selected order from `GET /sales-orders/:id`, copies its supported lines, and submits the selected `soNumber` as `salesOrderNo` in the Direct Sale create payload. The backend source/UAT behavior for linked-order stock deduction and persisted reference still requires end-to-end verification. Sales Order detail fields for gunny bags and additional/loading charges are not present in the verified contract.
- Dispatch: dispatchNumber, customerId, lorryNumber, driverName, driverMobile, dispatchStatus, dispatchDate, invoiceGenerated and lines. Each line has branchId, date, itemId, bharthi, quantity, loadedQuantity and pendingQuantity. Only Dispatched counts as completed.
- Receipt: **snake_case** receipt_no, customer_id, receipt_date, invoice_mode, invoice_no, amount, payment_mode, remarks, attachment_names, attachment_files, organization_id. GET /customer-receipts/next-no allocates the displayed number. Invoice mode selects an approved sale's actual invoice_no, not its ID. Cumulative mode sends null invoice_no. Supplied payment_mode contract is Cash or UPI. Customer receipt attachments are JSON-encoded strings containing parallel filename and data-URL arrays; the local backend schema stores them in text columns and has a 15 MiB JSON body limit. Mobile limits combined raw files to 10 MiB. The collection query omits attachment fields, and PUT overwrites those columns with null if omitted. The staging detail endpoint GET /customer-receipts/:id returns the full receipt, including both attachment fields; this route is not confirmed in every deployed environment. Edit falls back to the refreshed collection record if detail returns 404 but the requested ID is still listed, and requires an explicit attachment replacement before saving when attachment data is unavailable. New attachments append to existing metadata by default when the detail response supplies it; replacing is an explicit client choice. Confirm the same detail response contract in other deployed environments.
- Supplier payment: **camelCase** paymentNumber, supplierId, supplierName, date, invoiceMode, paymentMode, amount, purchaseInvoiceId, remarks, attachmentNames, attachmentFiles, organizationId. GET /supplier-payments/next-no supplies its number. Cumulative mode sends null purchaseInvoiceId. Partial payments are allowed.
- Labour: records contain labour_id, labour_name, type, attendance_date, shift, in_time, out_time, hours, morning_ot, evening_ot, ot_rate, loading_10_tons_amount, loading_20_tons_amount, payment_group_id. Do not submit computed ot_hours/total_ot_amount. Bulk and per-row updates may partially succeed; automatic retries are unsafe.
- Expense/income: branchId, date, paymentMode (Cash/Bank/UPI), transactionType (Expenses/Income), amount, description and attachments. Each attachment is {name,mimeType,data}, with a data: URL. App limits: five files, 5 MiB per file, 14 MiB total encoded request (server JSON limit is 15 MiB). Receipt/payment attachments are a different, unverified text-column encoding and are not uploaded here.

Loading & Dispatch reads the full nested-line collection from
`GET /loading-dispatch`; there is no verified detail endpoint, so View and Edit
refresh the list and resolve the selected database ID. Create and update both
use `POST /loading-dispatch`; updates include the existing dispatch ID and
loading-line IDs in the request body. Create first requests
`GET /loading-dispatch/next-number` and submits its `data.dispatchNumber` in the
request body, preserving the existing number on update. New dispatches use the
`Pending` status. Delete uses
`DELETE /loading-dispatch/:id`. Customer, branch, and item selectors reuse the
existing `GET /customers`, `GET /branches`, and `GET /items` lookups. The
`GET /gunny-bags` master lookup also populates the line's Bharthi selector,
using the existing Gunny Bag master fields (`id`/`bag_type_id`, `bag_name`,
and optional `bag_code`). The selected bag name is sent in the existing scalar
`bharthi` line field. This is an in-app mapping; the standalone Loading &
Dispatch API document was not present in the repository to verify any further
payload semantics. The lookup is organization-scoped and does not depend on the
selected branch. The separate status route is not used to infer or perform
approval transitions.

The standalone Cash & Bank expense screens have been removed from the mobile
app. Profit & Loss still reads the organization-scoped
`GET /cash-bank-expenses` envelope (`{success, data}`) to include approved
entries in its report; it does not expose expense-entry actions in Operations.

Mode values are deliberately spelled exactly as the server expects: tonage, lessing, tonagePercentage. Tonnage actual quantity = quantity × 1000 / (discount + 1000); lessing = quantity − discount. Pieces % creation/editing is blocked pending the missing calculation contract.

## Read-only lookups

GET /suppliers, /customers, /items, /branches, /warehouses, /gunny-bags, /labour-staff, /sales-orders. Super-admin scope selection also reads /organizations. No write methods or master screens are exposed for these.

## Reports and dashboard

There are no guessed /reports or /dashboard endpoints.

| Screen | Sources |
| --- | --- |
| Dashboard | suppliers, customers, purchase invoices, direct sales, loading dispatches, customer receipts (six parallel reads) |
| Purchase Register | purchase invoices + suppliers + current scope branches |
| Sales Register | direct sales + customers + branches |
| Supplier Statement | purchase invoices + supplier payments + suppliers |
| Customer Statement | approved direct sales + customer receipts + customers |
| Pending Dispatch | loading dispatches + customers + branches |
| Labour Attendance Details | GET /labour-attendance/details |
| P&L | GET /direct-sales + GET /purchase-invoices + GET /cash-bank-expenses + GET /profit-loss/stock-snapshot?fromDate=YYYY-MM-DD&toDate=YYYY-MM-DD |

Only the stock snapshot accepts fromDate/toDate query parameters. Date filtering, search and pagination for other lists are local.

Statements merge invoices and settlements in date/createdAt/ID order and begin the filtered running balance at zero. The Web P&L calculation and its current organization-wide scope are documented above. Stock rates divide valuation by units, with zero-unit protection.
