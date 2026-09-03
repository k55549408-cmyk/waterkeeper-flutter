class DeviceStatus {
  final String deviceId;
  final String? activeUntil;
  final bool blocked;
  final bool verified;
  final bool deleted;

  DeviceStatus({
    required this.deviceId,
    this.activeUntil,
    this.blocked = false,
    this.verified = false,
    this.deleted = false,
  });

  factory DeviceStatus.fromMap(String id, Map<String, dynamic> map) =>
      DeviceStatus(
        deviceId: id,
        activeUntil: map['active_until'],
        blocked: map['blocked'] ?? false,
        verified: map['verified'] ?? false,
        deleted: map['deleted'] ?? false,
      );

  Map<String, dynamic> toMap() => {
        if (activeUntil != null) 'active_until': activeUntil,
        'blocked': blocked,
        'verified': verified,
        'deleted': deleted,
      };
}
