class CityConfig {
  const CityConfig({
    this.city = 'jpa',
    this.name = 'João Pessoa',
    this.integrationMinutes = 120,
    this.integrationCardName = 'Passe Legal',
  });

  final String city;
  final String name;
  final int integrationMinutes;
  final String integrationCardName;

  factory CityConfig.fromJson(Map<String, dynamic> json) {
    return CityConfig(
      city: json['city'] as String? ?? 'jpa',
      name: json['name'] as String? ?? 'João Pessoa',
      integrationMinutes: (json['integrationMinutes'] as num?)?.toInt() ?? 120,
      integrationCardName:
          json['integrationCardName'] as String? ?? 'Passe Legal',
    );
  }
}
