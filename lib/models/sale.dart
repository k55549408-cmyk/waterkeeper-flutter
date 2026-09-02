class SaleItem {
  final String name;
  final double price;

  SaleItem({required this.name, required this.price});

  factory SaleItem.fromJson(Map<String, dynamic> json) => SaleItem(
        name: json['name'] ?? '',
        price: (json['price'] ?? 0).toDouble(),
      );

  Map<String, dynamic> toJson() => {'name': name, 'price': price};
}

class Sale {
  final String id;
  final String? customerName;
  final List<SaleItem> items;
  final double total;
  final DateTime date;

  Sale({
    required this.id,
    this.customerName,
    required this.items,
    required this.total,
    required this.date,
  });

  factory Sale.fromJson(Map<String, dynamic> json) => Sale(
        id: json['id'] ?? '',
        customerName: json['customerName'],
        items: (json['items'] as List? ?? [])
            .map((i) => SaleItem.fromJson(i))
            .toList(),
        total: (json['total'] ?? 0).toDouble(),
        date: DateTime.tryParse(json['date'] ?? '') ?? DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        if (customerName != null) 'customerName': customerName,
        'items': items.map((i) => i.toJson()).toList(),
        'total': total,
        'date': date.toIso8601String(),
      };
}
