import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'local_store_service.dart';
import '../models/product.dart';
import '../models/sale.dart';
import '../models/debt.dart';

/// يطابق exportBackup / importBackup بالأصل.
class BackupService {
  BackupService._();
  static final BackupService instance = BackupService._();

  Future<String> exportBackup() async {
    final products = await LocalStoreService.instance.loadProducts();
    final sales = await LocalStoreService.instance.loadSales();
    final debts = await LocalStoreService.instance.loadDebts();
    final storeName = await LocalStoreService.instance.getString(StorageKeys.username) ?? '';

    final payload = {
      'type': 'waterkeeper_backup',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'storeName': storeName,
      'items': products.map((p) => p.toJson()).toList(),
      'salesLog': sales.map((s) => s.toJson()).toList(),
      'debts': debts.map((d) => d.toJson()).toList(),
    };
    final jsonStr = const JsonEncoder.withIndent('  ').convert(payload);

    final dateStr = DateTime.now().toIso8601String().substring(0, 10);
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/نسخة-احتياطية-المتجر-$dateStr.json');
    await file.writeAsString(jsonStr);

    await Share.shareXFiles([XFile(file.path)], text: 'نسخة احتياطية من المتجر الافتراضي');
    return file.path;
  }

  /// يعيد null لو الملف غير صالح، أو خريطة البيانات المستخرجة للتأكيد قبل الاستبدال.
  Future<Map<String, dynamic>?> pickAndValidateBackupFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (result == null || result.files.single.path == null) return null;
    final file = File(result.files.single.path!);
    final content = await file.readAsString();
    Map<String, dynamic> data;
    try {
      data = jsonDecode(content) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
    if (data['type'] != 'waterkeeper_backup' ||
        data['items'] is! List ||
        data['salesLog'] is! List ||
        data['debts'] is! List) {
      return null;
    }
    return data;
  }

  /// يستبدل كل بيانات المتجر الحالية بمحتوى الملف — إجراء غير قابل للتراجع.
  Future<void> restoreFromBackup(Map<String, dynamic> data) async {
    final products = (data['items'] as List)
        .map((e) => Product.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final sales = (data['salesLog'] as List)
        .map((e) => Sale.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final debts = (data['debts'] as List)
        .map((e) => Debt.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    await LocalStoreService.instance.saveProducts(products);
    await LocalStoreService.instance.saveSales(sales);
    await LocalStoreService.instance.saveDebts(debts);
    final storeName = data['storeName'];
    if (storeName is String && storeName.trim().isNotEmpty) {
      await LocalStoreService.instance.setString(StorageKeys.username, storeName.trim());
    }
  }
}
