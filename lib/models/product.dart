class ProductVariant {
  final String id;
  final String name;
  final double price;
  final int stock;

  ProductVariant({
    required this.id,
    required this.name,
    required this.price,
    required this.stock,
  });

  factory ProductVariant.fromJson(Map<String, dynamic> json) {
    return ProductVariant(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      price: (json['price'] ?? 0).toDouble(),
      stock: (json['stock'] ?? 0) is bool
          ? ((json['stock'] as bool) ? 1 : 0)
          : (json['stock'] ?? 0).toInt(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'price': price,
        'stock': stock,
      };
}

class Product {
  final String id;
  String name;
  double price;
  String desc;
  String category;
  int stock;
  String? barcode;
  int orderCount;
  List<ProductVariant> variants;

  Product({
    required this.id,
    required this.name,
    required this.price,
    this.desc = '',
    this.category = '',
    this.stock = 0,
    this.barcode,
    this.orderCount = 0,
    this.variants = const [],
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'] ?? '',
      name: json['name'] ?? '',
      price: (json['price'] ?? 0).toDouble(),
      desc: json['desc'] ?? '',
      category: json['category'] ?? '',
      stock: (json['stock'] ?? 0) is bool
          ? ((json['stock'] as bool) ? 1 : 0)
          : (json['stock'] ?? 0).toInt(),
      barcode: json['barcode'],
      orderCount: (json['orderCount'] ?? 0).toInt(),
      variants: json['variants'] != null
          ? (json['variants'] as List)
              .map((v) => ProductVariant.fromJson(v))
              .toList()
          : [],
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'price': price,
        'desc': desc,
        'category': category,
        'stock': stock,
        if (barcode != null) 'barcode': barcode,
        'orderCount': orderCount,
        if (variants.isNotEmpty)
          'variants': variants.map((v) => v.toJson()).toList(),
      };

  bool get inStock =>
      stock > 0 || variants.any((v) => v.stock > 0);
}
