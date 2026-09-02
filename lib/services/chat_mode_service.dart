import '../services/local_store_service.dart';

/// يطابق CHAT_MODE_KEY بالأصل: اختيار نوع المساعد يُحفظ محليًا بدون صلاحية
/// زمنية، وقابل للتبديل بأي وقت بدون فقدان المحادثة.
enum ChatMode { basic, superMode }

class ChatModeService {
  ChatModeService._();
  static final ChatModeService instance = ChatModeService._();
  static const _key = 'waterkeeper_assistant_mode_v1';

  Future<ChatMode?> getMode() async {
    final v = await LocalStoreService.instance.getString(_key);
    if (v == 'basic') return ChatMode.basic;
    if (v == 'super') return ChatMode.superMode;
    return null;
  }

  Future<void> setMode(ChatMode mode) => LocalStoreService.instance
      .setString(_key, mode == ChatMode.superMode ? 'super' : 'basic');
}
