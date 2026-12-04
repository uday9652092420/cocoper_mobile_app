class EndPoints {
  // ============================================================
  // AUTH
  // ============================================================

  /// Existing COCOPER web authentication API.
  ///
  /// POST /auth/login
  ///
  /// Request:
  /// {
  ///   "email": "user@example.com",
  ///   "password": "password"
  /// }
  ///
  /// Response:
  /// {
  ///   "success": true,
  ///   "message": "Login successful",
  ///   "user": {
  ///     "id": "...",
  ///     "username": "...",
  ///     "full_name": null,
  ///     "role": "OWNER",
  ///     "is_super_admin": false,
  ///     "organization_id": "..."
  ///   },
  ///   "token": "...",
  ///   "tokenId": "...",
  ///   "expiresAt": 1762345678
  /// }
  static const String login = 'auth/login';

  /// Mobile bootstrap: logged-in user, organization, allocated branches and
  /// the default branch for the current session.
  ///
  /// GET /mobile/bootstrap  (Authorization: Bearer <token>)
  static const String mobileBootstrap = 'mobile/bootstrap';
  static const String resourceLanguages = 'resources/languages';
  static const String resourceTranslations = 'resources/translations';
  static const String mobileLabourAttendance = 'mobile/labour-attendance';
  static const String mobileLabourAttendanceToday =
      'mobile/labour-attendance/today';
  static const String mobileLabourAttendanceCheckIn =
      'mobile/labour-attendance/check-in';
  static const String mobileLabourAttendanceCheckOutToday =
      'mobile/labour-attendance/check-out';

  static String mobileLabourAttendanceCheckOut(String attendanceId) =>
      '$mobileLabourAttendance/$attendanceId/checkout';

  // ============================================================
  // DASHBOARD
  // ============================================================

  static const apiGetMobHomePage = 'MobProcess/GetMobHomePage';
  static const apiGetMobConfirmationDetails =
      'MobProcess/GetMobConfirmationDetails';
  static const apiGetCoupon = 'MobProcess/GetCoupon';
  static const apiMobChangeLang = 'MobProcess/MobChangeLang';
  static const apiMobLogout = 'MobProcess/MobLogout';

  // ============================================================
  // APPOINTMENT
  // ============================================================

  static const apiGetMobAllCategory = 'MobProcess/GetMobAllCategory';
  static const apiGetMobPhysicianByCategory =
      'MobProcess/GetMobPhysicianByCategory';
  static const apiGetMobSlotsByDoctorId = 'MobProcess/GetMobSlotsByDoctorId';
  static const apiGetMobReviews = 'MobProcess/GetMobReviews';
  static const apiGetMobFamilyMembers = 'MobProcess/GetMobFamilyMembers';
  static const apiSetFamilyMember = 'MobProcess/SetFamilyMember';
  static const apiGetMobRelation = 'MobProcess/GetMobRelation';
  static const apiGetMobDoctorDetail = 'MobProcess/GetMobDoctorDetail';
  static const apiGetMobAppointments = 'MobProcess/GetMobAppointments';

  // ============================================================
  // REPORTS
  // ============================================================

  static const apiGetMobPatientEMR = 'MobProcess/GetMobPatientEMR';
  static const apiGetMobEMRHistory = 'MobProcess/GetMobEMRHistory';
  static const apiGetMobPatientLab = 'MobProcess/GetMobPatientLab';
  static const apiGetMobLabHistory = 'MobProcess/GetMobLabHistory';
  static const apiGetMobPatientProcedure = 'MobProcess/GetMobPatientProcedure';
  static const apiGetMobProcedureHistory = 'MobProcess/GetMobProcedureHistory';
  static const apiGetMobPatientRadiology = 'MobProcess/GetMobPatientRadiology';
  static const apiGetMobRadiologyHistory = 'MobProcess/GetMobRadiologyHistory';
  static const apiGetMobPatientPrescription =
      'MobProcess/GetMobPatientPrescription';
  static const apiGetMobPrescriptionHistory =
      'MobProcess/GetMobPrescriptionHistory';
  static const apiGetMobPatientSickLeave = 'MobProcess/GetMobPatientSickLeave';
  static const apiGetMobSickLeave = 'MobProcess/GetMobSickLeave';
  static const apiGetMobPatientMedicalReport =
      'MobProcess/GetMobPatientMedicalReport';
  static const apiGetMobMedicalReport = 'MobProcess/GetMobMedicalReport';

  static const apimedicalReportId = 'MobProcess/medicalReportId';

  // ============================================================
  // OTHER
  // ============================================================

  static const apiGetMobOfferList = 'MobProcess/GetMobOfferList';
  static const apiGetMobOffers = 'MobProcess/GetMobOffers';
  static const apiGetMobAppMUser = 'MobProcess/GetMobAppMUser';
  static const apiGetMobReviewDetail = 'MobProcess/GetMobReviewDetail';
  static const apiGetMobWalletInfo = 'MobProcess/GetMobWalletInfo';
  static const apiSetMobAddMoneyWallet = 'MobProcess/SetMobAddMoneyWallet';
  static const apiGetMobNotification = 'MobProcess/GetMobNotification';
  static const apiGetMobClearNotification =
      'MobProcess/GetMobClearNotification';
  static const apiSetMobBookFollowUp = 'MobProcess/SetMobBookFollowUp';
  static const apiSetMobStarRating = 'MobProcess/SetMobStarRating';

  static const apiMobCancelAppointment = 'MobProcess/MobCancelAppointment';
  static const apiMobUploadPatientimage = 'MobProcess/MobUploadPatientimage';
  static const apideleteImage = 'patientmaster/deleteImage';
  static const apiGetMobAppointmentDetail =
      'MobProcess/GetMobAppointmentDetail';
  static const apiSetMobRescheduleAppointment =
      'MobProcess/SetMobRescheduleAppointment';
  static const apiUpdateMobFamilyMember = 'MobProcess/UpdateMobFamilyMember';
  static const apiSetMobPatientMaster = 'MobProcess/SetMobPatientMaster';
  static const apiGetMobLocationById = 'MobProcess/GetMobLocationById';

  // ============================================================
  // MASTER / REGISTRATION
  // ============================================================

  static const apiGetReligionAll = 'MasterProcessI/GetReligionAll';

  static const apigetAll = 'country/getAll';

  static const apiGetOccupationAll = 'MasterProcessI/GetOccupationAll';

  static const apigetreferencegroupid20 =
      'ReferenceValue/getreferencegroupid/20';

  static const apigetreferencegroupid5 = 'ReferenceValue/getreferencegroupid/5';

  static const apigetreferencegroupid3 = 'ReferenceValue/getreferencegroupid/3';

  // ============================================================
  // PURCHASE ORDER
  // ============================================================

  static const String purchaseOrders = 'purchase-orders';
  static const String suppliers = 'suppliers';
  static const String items = 'items';
  static const String branches = 'branches';

  // ============================================================
  // SALES ORDER
  // ============================================================

  static const String salesOrders = 'sales-orders';
  static const String customers = 'customers';

  // ============================================================
  // DIRECT SALES
  // ============================================================

  static const String directSales = 'direct-sales';
  static const String gunnyBags = 'gunny-bags';

  // ============================================================
  // PURCHASE INVOICE
  // ============================================================

  static const String purchaseInvoices = 'purchase-invoices';

  // ============================================================
  // LOADING & DISPATCH
  // ============================================================

  static const String loadingDispatches = 'loading-dispatch';
  static const String nextLoadingDispatchNumber =
      '$loadingDispatches/next-number';
  static String loadingDispatch(String id) => '$loadingDispatches/$id';
  static String loadingDispatchStatus(String id) =>
      '${loadingDispatch(id)}/status';

  // ============================================================
  // CUSTOMER RECEIPTS
  // ============================================================

  static const String customerReceipts = 'customer-receipts';
  static const String nextCustomerReceiptNumber = '$customerReceipts/next-no';
  static const String supplierReceipts = '$customerReceipts/suppliers';
  static const String nextSupplierReceiptNumber = '$supplierReceipts/next-no';
  static String customerReceiptCumulative(String customerId) =>
      '$customerReceipts/cumulative/$customerId';
  static String customerReceipt(String id) => '$customerReceipts/$id';
  static String customerReceiptApproval(String id) =>
      '${customerReceipt(id)}/approve';

  // ============================================================
  // SUPPLIER PAYMENTS
  // ============================================================

  static const String supplierPayments = 'supplier-payments';
  static const String nextSupplierPaymentNumber = '$supplierPayments/next-no';
  static String supplierPaymentCumulative(String supplierId) =>
      '$supplierPayments/cumulative/$supplierId';
  static String supplierPayment(String id) => '$supplierPayments/$id';
  static String supplierPaymentApproval(String id) =>
      '${supplierPayment(id)}/approve';

  // ============================================================
  // CASH & BANK EXPENSES
  // ============================================================

  static const String cashBankExpenses = 'cash-bank-expenses';
  static const String profitLossStockSnapshot = 'profit-loss/stock-snapshot';

  // ============================================================
  // FINANCE JOURNALS
  // ============================================================

  static const String financeJournals = 'finance/journals';
  static const String financeAccounts = 'finance/accounts';
  static const String financeTaxCategories = 'finance/tax-categories';
  static const String financeBankAccounts = 'finance/bank-accounts';
  static String financeJournal(String id) => '$financeJournals/$id';
  static String financeJournalPost(String id) => '${financeJournal(id)}/post';
  static String financeJournalReverse(String id) =>
      '${financeJournal(id)}/reverse';

  // ============================================================
  // BAG PURCHASE
  // ============================================================

  static const String bagPurchases = 'bag-purchases';
  static String bagPurchase(String id) => '$bagPurchases/$id';
  static const String nextBagPurchaseNumber = '$bagPurchases/next-no';
}
