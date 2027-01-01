class LauncherInstance {
  final String id;
  final String name;
  final String minecraftVersion;
  final String loader;
  final String? loaderVersion;
  final String? iconPath;
  final DateTime createdAt;
  final String? modpackProjectId;

  const LauncherInstance({
    required this.id,
    required this.name,
    required this.minecraftVersion,
    this.loader = 'Vanilla',
    this.loaderVersion,
    this.iconPath,
    required this.createdAt,
    this.modpackProjectId,
  });

  factory LauncherInstance.fromJson(Map<String, dynamic> json) {
    return LauncherInstance(
      id: json['id'] as String,
      name: json['name'] as String,
      minecraftVersion: json['minecraftVersion'] as String,
      loader: json['loader'] as String? ?? 'Vanilla',
      loaderVersion: json['loaderVersion'] as String?,
      iconPath: json['iconPath'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      modpackProjectId: json['modpackProjectId'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'minecraftVersion': minecraftVersion,
    'loader': loader,
    'loaderVersion': loaderVersion,
    'iconPath': iconPath,
    'createdAt': createdAt.toIso8601String(),
    'modpackProjectId': modpackProjectId,
  };
}
