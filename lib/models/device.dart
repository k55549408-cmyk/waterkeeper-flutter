class DeviceStatus {
  final String deviceId;
  final String? activeUntil;
  final bool blocked;
  final bool verified;

  DeviceStatus({
    required this.deviceId,
    this.activeUntil,
    this.blocked = false,
    this.verified = false,
  });

  factory DeviceStatus.fromMap(String id, Map<String, dynamic> map) =>
      DeviceStatus(
        deviceId: id,
        activeUntil: map['active_until'],
        blocked: map['blocked'] ?? false,
        verified: map['verified'] ?? false,
      );

  Map<String, dynamic> toMap() => {
        if (activeUntil != null) 'active_until': activeUntil,
        'blocked': blocked,
        'verified': verified,
      };
}
