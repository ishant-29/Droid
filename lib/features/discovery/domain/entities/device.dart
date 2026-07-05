class Device {
  final String id;
  final String name;
  final String ip;
  final int port;
  final String platform;
  final String hostname;

  const Device({
    required this.id,
    required this.name,
    required this.ip,
    required this.port,
    required this.platform,
    this.hostname = '',
  });

  Device copyWith({
    String? id,
    String? name,
    String? ip,
    int? port,
    String? platform,
    String? hostname,
  }) {
    return Device(
      id: id ?? this.id,
      name: name ?? this.name,
      ip: ip ?? this.ip,
      port: port ?? this.port,
      platform: platform ?? this.platform,
      hostname: hostname ?? this.hostname,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is Device && runtimeType == other.runtimeType && id == other.id;
  }

  @override
  int get hashCode => id.hashCode;
}
