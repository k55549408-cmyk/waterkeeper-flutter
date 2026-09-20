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
      innerGradient: const LinearGradient(
        begin: Alignment(-0.6, -1),
        end: Alignment(0.6, 1),
        colors: [AppColors.panelHighlight, AppColors.panel],
        stops: [0, 0.6],
      ),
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
                color: AppColors.goldBright.withOpacity(.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.goldPale.withOpacity(.45)),
              ),
              child: Text(
                product.category.isEmpty ? 'غذائي' : product.category,
                style: const TextStyle(
                    color: AppColors.goldBright,
                    fontSize: 11,
                    fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              product.name,
              style: const TextStyle(
                color: AppColors.ivory,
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
                  child: OutlinedButton(
                    onPressed: onEdit,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.sage,
                      side: BorderSide(color: Colors.white.withOpacity(.15)),
                    ),
                    child: const Text('تعديل'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: onDelete,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      side: BorderSide(color: AppColors.danger.withOpacity(.4)),
                    ),
                    child: const Text('حذف'),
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
                style: const TextStyle(color: AppColors.ivory, fontSize: 13)),
          ),
          Row(
            children: [
              Text(fmtPrice(price),
                  style: const TextStyle(
                      color: AppColors.goldBright,
                      fontWeight: FontWeight.w700,
                      fontSize: 13)),
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: (inStock ? const Color(0xFF7AA874) : AppColors.danger)
                      .withOpacity(.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  inStock ? 'متوفر ($stock)' : 'غير متوفر',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: inStock ? const Color(0xFF9FCB93) : const Color(0xFFE1998E),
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
