import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/llm_service.dart';
import '../theme.dart';

class _Msg {
  String text;
  final bool fromUser;
  _Msg(this.text, this.fromUser);
}

enum _LlmState { checking, notInstalled, downloading, ready }

/// مساعد المتجر: كتابة حرة. موديل محلي مجاني بيفهم الطلب، والكود بينفّذه
/// (استعلامات، إضافة منتجات، فواتير، ديون، حالة الحساب).
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  final _scroll = ScrollController();
  final _input = TextEditingController();
  final List<_Msg> _msgs = [
    _Msg(
        'أهلًا! أنا مساعد متجرك. اكتب طلبك بحرية، مثلًا:\n'
        '• كم بعت اليوم؟\n'
        '• ضيف منتج كولا بسعر 500 وعدد 20\n'
        '• سجل لأحمد 3 كولا\n'
        '• سجل دين على سعيد 2 شيبس\n'
        '• سعيد سدد 1000\n'
        '• شو حالة اشتراكي؟\n'
        'أي عملية بتغيّر بياناتك بسألك أأكّد قبل ما أنفّذها.',
        false),
  ];
  bool _busy = false;
  _LlmState _llm = _LlmState.checking;
  int _progress = 0;
  String? _llmError;

  @override
  void initState() {
    super.initState();
    LlmService.instance.isInstalled().then((ok) {
      if (mounted) setState(() => _llm = ok ? _LlmState.ready : _LlmState.notInstalled);
    });
  }

  @override
  void dispose() {
    LlmService.instance.release();
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(_scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    });
  }

  Future<bool> _confirm(String summary) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.panel2,
        title: const Text('تأكيد العملية', style: TextStyle(color: AppColors.ivory)),
        content: Text(summary,
            style: const TextStyle(color: AppColors.ivory, height: 1.6)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تأكيد')),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _askFree() async {
    final q = _input.text.trim();
    if (q.isEmpty || _busy || _llm != _LlmState.ready) return;
    _input.clear();
    final reply = _Msg('...', false);
    setState(() {
      _busy = true;
      _msgs.add(_Msg(q, true));
      _msgs.add(reply);
    });
    _toEnd();
    try {
      await LlmService.instance.handle(
        q,
        onText: (t) {
          if (!mounted) return;
          setState(() => reply.text = t);
          _toEnd();
        },
        confirm: _confirm,
      );
    } catch (_) {
      if (mounted) {
        setState(() => reply.text = 'تعذّر تشغيل المساعد الذكي على هالجهاز.');
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _enable() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.panel2,
        title: const Text('تفعيل المساعد الذكي', style: TextStyle(color: AppColors.ivory)),
        content: Text(
          'رح ينزّل ملف الموديل (${LlmService.modelSizeLabel}) مرة وحدة، ويفضّل تكون على واي فاي '
          'وتخلّي التطبيق مفتوح. بعدها بيشتغل على جهازك بدون إنترنت وبدون حد للأسئلة، '
          'وبيانات متجرك ما بتطلع من جهازك.',
          style: const TextStyle(color: AppColors.sage, height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('تنزيل')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _llm = _LlmState.downloading;
      _progress = 0;
      _llmError = null;
    });
    try {
      await LlmService.instance.install(onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      });
      if (mounted) setState(() => _llm = _LlmState.ready);
    } catch (_) {
      if (mounted) {
        setState(() {
          _llm = _LlmState.notInstalled;
          _llmError = 'فشل التنزيل. تأكد من الإنترنت والمساحة وحاول مرة ثانية.';
        });
      }
    }
  }

  Widget _llmBar() {
    switch (_llm) {
      case _LlmState.checking:
        return const SizedBox.shrink();
      case _LlmState.notInstalled:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_llmError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(_llmError!,
                    style: const TextStyle(color: AppColors.danger, fontSize: 12)),
              ),
            AppButton(
              onPressed: _enable,
              height: 44,
              child: const Text('تفعيل المساعد الذكي (مجاني)'),
            ),
          ],
        );
      case _LlmState.downloading:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinearProgressIndicator(
              value: _progress <= 0 ? null : _progress / 100,
              color: AppColors.teal,
              backgroundColor: AppColors.line,
              minHeight: 6,
            ),
            const SizedBox(height: 6),
            Text('جاري التنزيل... $_progress% (خلّي التطبيق مفتوح)',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.sage, fontSize: 12)),
          ],
        );
      case _LlmState.ready:
        return Row(
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                enabled: !_busy,
                minLines: 1,
                maxLines: 3,
                maxLength: 200,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _askFree(),
                style: const TextStyle(color: AppColors.ivory),
                decoration: InputDecoration(
                  counterText: '',
                  hintText: 'اكتب سؤالك عن متجرك...',
                  hintStyle: const TextStyle(color: Colors.black38),
                  filled: true,
                  fillColor: AppColors.panel2,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(999),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            GlassCircle(
              size: 46,
              color: AppColors.teal,
              borderWidth: 0,
              child: IconButton(
                onPressed: _busy ? null : _askFree,
                icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
              ),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return LuxuryBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          elevation: 0,
          backgroundColor: AppColors.charcoal,
          foregroundColor: Colors.white,
          systemOverlayStyle: SystemUiOverlayStyle.light,
          title: const Text('مساعد المتجر',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(16),
                itemCount: _msgs.length,
                itemBuilder: (_, i) => _Bubble(msg: _msgs[i]),
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                decoration: const BoxDecoration(
                  color: AppColors.panel,
                  border: Border(top: BorderSide(color: AppColors.line)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _llmBar(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final _Msg msg;
  const _Bubble({required this.msg});

  @override
  Widget build(BuildContext context) {
    final user = msg.fromUser;
    return Align(
      alignment: user ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .8),
        decoration: BoxDecoration(
          color: user ? AppColors.teal : AppColors.panel2,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          msg.text,
          style: TextStyle(
              color: user ? Colors.white : AppColors.ivory, fontSize: 14, height: 1.5),
        ),
      ),
    );
  }
}
