import 'sale.dart';

class Debt {
  final String id;
  String name;
  double amount;
  List<SaleItem> items;
  final DateTime date;
  bool paid;

  Debt({
    required this.id,
    required this.name,
    required this.amount,
    this.items = const [],
    required this.date,
    this.paid = false,
  });

  factory Debt.fromJson(Map<String, dynamic> json) => Debt(
        id: json['id'] ?? '',
        name: json['name'] ?? '',
        amount: (json['amount'] ?? 0).toDouble(),
        items: (json['items'] as List? ?? [])
            .map((i) => SaleItem.fromJson(i))
            .toList(),
        date: DateTime.tryParse(json['date'] ?? '') ?? DateTime.now(),
        paid: json['paid'] ?? false,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'amount': amount,
        'items': items.map((i) => i.toJson()).toList(),
        'date': date.toIso8601String(),
        'paid': paid,
      };
}
