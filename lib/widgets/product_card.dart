import 'package:flutter/material.dart';
import '../models/product.dart';
import '../theme.dart';

class ProductCard extends StatelessWidget {
  final Product product;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const ProductCard({
    super.key,
    required this.product,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final out = !product.inStock;
    return GoldGradientBorder(
      radius: 16,
      width: 1.1,
      innerColor: AppColors.charcoal,
      borderColor: AppColors.teal,
      child: Padding(
      padding: const EdgeInsets.all(16),
      child: Opacity(
        opacity: out ? .72 : 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white.withOpacity(.35)),
              ),
              child: Text(
                product.category.isEmpty ? 'غذائي' : product.category,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              product.name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            if (product.variants.isNotEmpty)
              ...product.variants.map((v) => _variantRow(v.name, v.price, v.stock > 0, v.stock))
            else
              _variantRow('', product.price, !out, product.stock),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    onPressed: onEdit,
                    height: 44,
                    child: const Text('تعديل'),
                  ),
                ),
                const SizedBox(width: 8),
                // الحذف إجراء خطر: ثانوي (حدّ فحمي) كي لا يكون أبرز من التعديل.
                Expanded(
                  child: Opacity(
                    opacity: 1,
                    child: Container(
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: Colors.white, width: 1.4),
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: onDelete,
                          splashColor: Colors.white.withOpacity(.15),
                          child: const Center(
                            child: Text('حذف',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      ),
    );
  }

  Widget _variantRow(String name, double price, bool inStock, int stock) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(name,
                style: const TextStyle(color: Colors.white, fontSize: 13)),
          ),
          Row(
            children: [
              Text(fmtPrice(price),
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13)),
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: inStock ? AppColors.teal : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                  border: inStock
                      ? null
                      : Border.all(color: Colors.white.withOpacity(.6)),
                ),
                child: Text(
                  inStock ? 'متوفر ($stock)' : 'غير متوفر',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
