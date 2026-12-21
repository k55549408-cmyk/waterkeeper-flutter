import 'package:flutter/material.dart';
import '../services/llm_service.dart';
import '../services/model_downloader.dart';
import '../theme.dart';

class _Msg {
  String text;
  final bool fromUser;
  _Msg(this.text, this.fromUser);
}

enum _LlmState { checking, notInstalled, downloading, verifying, ready }

/// مساعد المتجر: كتابة حرة. موديل محلي مجاني بيفهم الطلب، والكود بينفّذه
/// (استعلامات، إضافة منتجات، فواتير، ديون، حالة الحساب).
///
/// هاد "لوحة" بدون Scaffold/AppBar — بتنعرض كتبويب ثاني داخل شاشة المحادثة مع
/// المطوّر (MyIssuesScreen). خلفيتها شفافة حتى تظهر خلفية المحادثة تحتها.
class AssistantPanel extends StatefulWidget {
  const AssistantPanel({super.key});

  @override
  State<AssistantPanel> createState() => AssistantPanelState();
}

class AssistantPanelState extends State<AssistantPanel>
    with AutomaticKeepAliveClientMixin {
  final _scroll = ScrollController();
  final _input = TextEditingController();
  static _Msg _welcome() => _Msg('كيف يمكنني مساعدتك؟', false);

  final List<_Msg> _msgs = [_welcome()];
  bool _busy = false;
  _LlmState _llm = _LlmState.checking;
  int _progress = 0;
  int _stage = 1;
  int _verifyPct = 0;
  bool _paused = false;
  String? _llmError;

  // بيضل حيّ لما التاجر يبدّل بين التبويبين (حتى ما تضيع الرسائل).
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _input.addListener(_warmOnType);
    final inst = LlmService.instance.installState;
    inst.addListener(_onInstall);
    if (inst.value.running) {
      // التنزيل شغّال من قبل (التاجر طلع ورجع): منعرض تقدّمه مباشرة.
      _onInstall();
    } else {
      LlmService.instance.isInstalled().then((ok) {
        if (!mounted) return;
        setState(() => _llm = ok ? _LlmState.ready : _LlmState.notInstalled);
        if (!ok) {
          // تنزيل شغّال/موقوف/منتهي من قبل (مثلًا التاجر سكّر التطبيق وفتحه)؟
          if (inst.value.phase == LlmInstallPhase.failed) _onInstall();
          LlmService.instance.attach();
        }
      });
    }
  }

  /// بيزامن شاشة المساعد مع حالة التنزيل بالخدمة.
  void _onInstall() {
    if (!mounted) return;
    final s = LlmService.instance.installState.value;
    setState(() {
      switch (s.phase) {
        case LlmInstallPhase.downloading:
        case LlmInstallPhase.paused:
          _llm = _LlmState.downloading;
          _paused = s.phase == LlmInstallPhase.paused;
          _progress = s.progress;
          _stage = s.stage;
          _llmError = null;
          break;
        case LlmInstallPhase.verifying:
          _llm = _LlmState.verifying;
          _verifyPct = s.verifyPct;
          break;
        case LlmInstallPhase.done:
          // خلص التنزيل والفحص: منخفي شريط المراحل ومنبدأ كأنها أول محادثة.
          _llm = _LlmState.ready;
          _llmError = null;
          _msgs
            ..clear()
            ..add(_welcome());
          break;
        case LlmInstallPhase.failed:
          _llm = _LlmState.notInstalled;
          _llmError = s.error;
          break;
        case LlmInstallPhase.idle:
          break;
      }
    });
  }

  bool _warmed = false;

  /// أول ما التاجر يبدأ يكتب: منحمّل الموديل بالخلفية (أسرع جواب أول).
  void _warmOnType() {
    if (_warmed || _llm != _LlmState.ready || _input.text.isEmpty) return;
    _warmed = true;
    LlmService.instance.warmUp();
  }

  @override
  void dispose() {
    // التنزيل مستقل عن الشاشة: لو طلع التاجر منها بيكمل بالخلفية.
    LlmService.instance.installState.removeListener(_onInstall);
    LlmService.instance.release();
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  /// مسح محادثة المساعد (بيرجّع رسالة الترحيب بس). بيطلب تأكيد، وما بيمس
  /// الموديل ولا بيانات المتجر.
  Future<void> clearChat() async {
    if (_busy) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('استنى المساعد يخلّص جوابه وبعدين امسح')),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.panel2,
        title: const Text('مسح المحادثة', style: TextStyle(color: AppColors.ivory)),
        content: const Text('رح تنمسح محادثتك مع المساعد من الشاشة. بيانات متجرك ما بتتأثر.',
            style: TextStyle(color: AppColors.sage, height: 1.5)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('مسح', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    LlmService.instance.clearPending();
    setState(() {
      _msgs
        ..clear()
        ..add(_welcome());
    });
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
          'رح ينزّل ملف الموديل (${LlmService.modelSizeLabel}) مرة وحدة، ويفضّل تكون على واي فاي. '
          'التنزيل بيكمل بالخلفية وبتشوف تقدّمه بإشعار، فبتقدر تطلع من الشاشة أو من التطبيق '
          'وتكمل شغلك. لو انقطع النت بيكمّل من وين وقف. بعدها بيشتغل على جهازك بدون إنترنت '
          'وبدون حد للأسئلة، وبيانات متجرك ما بتطلع من جهازك.',
          style: const TextStyle(color: AppColors.sage, height: 1.5),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('موافق')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _llm = _LlmState.downloading;
      _progress = 0;
      _stage = 1;
      _verifyPct = 0;
      _paused = false;
      _llmError = null;
    });
    // إذن الإشعارات (أندرويد 13+) قبل ما يبدأ التنزيل، وبعدها ببدأ بالخلفية.
    await ModelDownloader.askNotificationPermission();
    LlmService.instance.startInstall();
  }

  /// شريط الكتابة بنفس شكل شريط المحادثة مع المطوّر (فحمي + حقل داكن + زر
  /// إرسال تركوازي دائري).
  Widget _llmBar() {
    switch (_llm) {
      case _LlmState.checking:
        return const SizedBox(height: 46);
      case _LlmState.notInstalled:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_llmError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(_llmError!,
                    style: const TextStyle(color: Colors.white, fontSize: 12)),
              ),
            SizedBox(
              height: 46,
              child: FilledButton(
                onPressed: _enable,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.teal,
                  foregroundColor: Colors.white,
                  shape: const StadiumBorder(),
                ),
                child: const Text('تفعيل المساعد الذكي (مجاني)',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        );
      case _LlmState.downloading:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 8 شرائح: كل شريحة = مرحلة، بتتعبّى لما تخلص.
            Row(
              children: List.generate(LlmService.stages, (i) {
                final v = (_progress / 100 * LlmService.stages - i)
                    .clamp(0.0, 1.0)
                    .toDouble();
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: v,
                        color: AppColors.teal,
                        backgroundColor: Colors.white.withOpacity(.18),
                        minHeight: 6,
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 8),
            Text(
                _paused
                    ? 'التنزيل متوقف مؤقتًا — $_progress%'
                    : 'جاري التنزيل — $_progress%\n'
                        'بيكمل بالخلفية حتى لو طلعت من التطبيق. لو انقطع النت بيكمّل من وين وقف.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.5)),
            Align(
              alignment: Alignment.center,
              child: TextButton(
                onPressed: _paused
                    ? LlmService.instance.resumeInstall
                    : LlmService.instance.pauseInstall,
                child: Text(_paused ? 'استئناف' : 'إيقاف مؤقت',
                    style: const TextStyle(color: Colors.white)),
              ),
            ),
          ],
        );
      case _LlmState.verifying:
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: _verifyPct <= 0 ? null : _verifyPct / 100,
                color: AppColors.teal,
                backgroundColor: Colors.white.withOpacity(.18),
                minHeight: 6,
              ),
            ),
            const SizedBox(height: 8),
            Text(
                'اكتمل التنزيل — جاري تجميع الملفات وفحصها'
                '${_verifyPct > 0 ? ' $_verifyPct%' : ''}\n'
                'لحظات وبيصير المساعد جاهز.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.5)),
          ],
        );
      case _LlmState.ready:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 46),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: AppColors.chatBg,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: TextField(
                  controller: _input,
                  enabled: !_busy,
                  cursorColor: Colors.white,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 200,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _askFree(),
                  style: const TextStyle(
                      color: Colors.white, fontSize: 14.5, height: 1.4),
                  decoration: InputDecoration(
                    filled: false,
                    fillColor: Colors.transparent,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    isDense: true,
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    hintText: 'اكتب سؤالك عن متجرك...',
                    hintStyle: TextStyle(
                        color: Colors.white.withOpacity(.5), fontSize: 14),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _busy ? null : _askFree,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _busy ? AppColors.goldDeep : AppColors.teal,
                ),
                child: _busy
                    ? const Padding(
                        padding: EdgeInsets.all(13),
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send_rounded, color: Colors.white, size: 21),
              ),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // مطلوب لـ AutomaticKeepAliveClientMixin
    return Column(
      children: [
        Expanded(
          child: ListView.builder(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
            itemCount: _msgs.length,
            itemBuilder: (_, i) => _Bubble(msg: _msgs[i]),
          ),
        ),
        SafeArea(
          top: false,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            color: AppColors.charcoal,
            child: _llmBar(),
          ),
        ),
      ],
    );
  }
}

/// كبسولة رسالة. الشكل والحجم بيتغيّروا حسب طول النص:
///  - سطر واحد: كبسولة كاملة (طرفين نصف دائريين) بحجم النص بالضبط.
///  - 2–3 أسطر: مستطيل دائري الزوايا بقوة (شكل حبّة).
///  - جواب طويل (4+ أسطر): كبسولة أكبر بحشوة أوسع وزاوية صغيرة جهة المتكلّم.
/// رد المساعد تركوازي غامق بخط أبيض، ورسائل التاجر فحمي رمادي بخط أبيض.
class _Bubble extends StatelessWidget {
  final _Msg msg;
  const _Bubble({required this.msg});

  static const _userColor = Color(0xFF3A3D40); // رمادي فحمي
  static const _botColor = AppColors.teal; // تركوازي غامق
  static const _labelColor = Color(0xFFE3B94F); // ذهبي: سمة "المساعد الذكي"
  static const _style =
      TextStyle(color: Colors.white, fontSize: 14.5, height: 1.5);

  @override
  Widget build(BuildContext context) {
    final user = msg.fromUser;
    final maxWidth = MediaQuery.of(context).size.width * .78;

    // نقيس النص لنعرف عدد الأسطر (بعد خصم الحشوة الأفقية الأقصى).
    final tp = TextPainter(
      text: TextSpan(text: msg.text, style: _style),
      textDirection: Directionality.of(context),
    )..layout(maxWidth: maxWidth - 40);
    // رد المساعد فيه سطر إضافي (سمة "المساعد الذكي") فوق النص.
    final lines = tp.computeLineMetrics().length + (user ? 0 : 1);
    tp.dispose();

    final EdgeInsets padding;
    final BorderRadiusGeometry radius;
    if (lines <= 1) {
      padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 10);
      radius = BorderRadius.circular(999);
    } else if (lines <= 3) {
      padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 12);
      radius = BorderRadius.circular(26);
    } else {
      padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 15);
      // الزاوية السفلية من جهة المتكلّم أصغر (ذيل خفيف).
      radius = BorderRadiusDirectional.only(
        topStart: const Radius.circular(24),
        topEnd: const Radius.circular(24),
        bottomStart: Radius.circular(user ? 6 : 24),
        bottomEnd: Radius.circular(user ? 24 : 6),
      );
    }

    final bubble = Container(
      padding: padding,
      constraints: BoxConstraints(maxWidth: maxWidth),
      decoration: BoxDecoration(
        color: user ? _userColor : _botColor,
        borderRadius: radius,
      ),
      child: user
          ? Text(msg.text, style: _style)
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // سمة "المساعد الذكي" + شارة التوثيق: داخل الكبسولة، أعلى الرسالة،
                // بخط ذهبي مختلف عن لون الجواب.
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: _labelColor.withOpacity(.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: _labelColor, width: 1.1),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('المساعد الذكي',
                          style: TextStyle(
                              color: _labelColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w700)),
                      SizedBox(width: 4),
                      Icon(Icons.verified_rounded, size: 15, color: _labelColor),
                    ],
                  ),
                ),
                const SizedBox(height: 7),
                Text(msg.text, style: _style),
              ],
            ),
    );

    return Align(
      alignment: user ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: bubble,
      ),
    );
  }
}
