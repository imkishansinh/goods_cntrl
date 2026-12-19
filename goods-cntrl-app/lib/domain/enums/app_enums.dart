enum UserType {
  admin('ADMIN', 'Admin'),
  manufacturer('MANUFACTURER', 'Manufacturer'),
  distributor('DISTRIBUTOR', 'Distributor'),
  dealer('DEALER', 'Dealer'),
  carpenter('CARPENTER', 'Carpenter');

  const UserType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static UserType fromDb(String value) => UserType.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => UserType.carpenter,
      );
}

enum UserStatus {
  pending('PENDING', 'Pending'),
  active('ACTIVE', 'Active'),
  blocked('BLOCKED', 'Blocked');

  const UserStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static UserStatus fromDb(String value) => UserStatus.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => UserStatus.pending,
      );
}

enum GenderType {
  male('MALE', 'Male'),
  female('FEMALE', 'Female'),
  other('OTHER', 'Other');

  const GenderType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static GenderType fromDb(String value) => GenderType.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => GenderType.male,
      );
}

enum BusinessType {
  manufacturer('MANUFACTURER', 'Manufacturer'),
  distributor('DISTRIBUTOR', 'Distributor'),
  dealer('DEALER', 'Dealer');

  const BusinessType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static BusinessType fromDb(String value) => BusinessType.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => BusinessType.manufacturer,
      );
}

enum BusinessStatus {
  pending('PENDING', 'Pending'),
  active('ACTIVE', 'Active'),
  inactive('INACTIVE', 'Inactive'),
  blocked('BLOCKED', 'Blocked');

  const BusinessStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static BusinessStatus fromDb(String value) => BusinessStatus.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => BusinessStatus.pending,
      );
}

enum BusinessRole {
  mo('MO', 'Manufacturer Owner'),
  ma('MA', 'Manufacturer Accountant'),
  doRole('DO', 'Distributor Owner'),
  da('DA', 'Distributor Accountant'),
  dlo('DLO', 'Dealer Owner'),
  dla('DLA', 'Dealer Accountant');

  const BusinessRole(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static BusinessRole fromDb(String value) => BusinessRole.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => BusinessRole.mo,
      );
}

enum AccessStatus {
  pending('PENDING', 'Pending'),
  active('ACTIVE', 'Active'),
  inactive('INACTIVE', 'Inactive'),
  blocked('BLOCKED', 'Blocked');

  const AccessStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static AccessStatus fromDb(String value) => AccessStatus.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => AccessStatus.pending,
      );
}

enum OrderStatus {
  ordered('ORDERED', 'Ordered'),
  pending('PENDING', 'Pending'),
  accepted('ACCEPTED', 'Accepted'),
  completed('COMPLETED', 'Completed'),
  rejected('REJECTED', 'Rejected');

  const OrderStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static OrderStatus fromDb(String value) => OrderStatus.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => OrderStatus.ordered,
      );
}

enum OrderType {
  carpenter('CARPENTER', 'Carpenter Order'),
  dealer('DEALER', 'Dealer Order'),
  distributor('DISTRIBUTOR', 'Distributor Order');

  const OrderType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static OrderType fromDb(String value) => OrderType.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => OrderType.carpenter,
      );
}

/// Shared status filter chip mapping used across all Orders tabs
/// (Manufacturer, Distributor, Dealer, Carpenter).
/// Update labels or status groupings here to change them everywhere.
enum OrderStatusFilter {
  active(
    'Active',
    [OrderStatus.ordered, OrderStatus.pending, OrderStatus.accepted],
  ),
  pending(
    'Pending',
    [OrderStatus.ordered, OrderStatus.pending],
  ),
  completed(
    'Completed',
    [OrderStatus.completed],
  ),
  rejected(
    'Rejected',
    [OrderStatus.rejected],
  );

  const OrderStatusFilter(this.label, this.statuses);
  final String label;
  final List<OrderStatus> statuses;

  static const OrderStatusFilter defaultFilter = OrderStatusFilter.active;
}

enum PaymentStatus {
  notApplicable('NOT_APPLICABLE', 'N/A'),
  pending('PENDING', 'Payment Pending'),
  paid('PAID', 'Paid');

  const PaymentStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static PaymentStatus fromDb(String value) => PaymentStatus.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => PaymentStatus.notApplicable,
      );
}

enum KycPolicy {
  disabled('DISABLED', 'Disabled'),
  optional('OPTIONAL', 'Optional'),
  mandatory('MANDATORY', 'Mandatory');

  const KycPolicy(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static KycPolicy fromDb(String value) => KycPolicy.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => KycPolicy.optional,
      );
}

enum KycDocumentType {
  aadhaarImage('AADHAAR_IMAGE', 'Aadhaar Photo (Front & Back)'),
  aadhaarPdf('AADHAAR_PDF', 'Aadhaar PDF');

  const KycDocumentType(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static KycDocumentType fromDb(String value) =>
      KycDocumentType.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => KycDocumentType.aadhaarImage,
      );
}

enum KycStatus {
  submitted('SUBMITTED', 'Pending Verification'),
  verified('VERIFIED', 'Verified'),
  rejected('REJECTED', 'Rejected');

  const KycStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static KycStatus fromDb(String value) => KycStatus.values.firstWhere(
        (e) => e.dbValue == value,
        orElse: () => KycStatus.submitted,
      );
}
