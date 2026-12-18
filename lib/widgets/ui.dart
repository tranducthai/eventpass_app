import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/config.dart';
import '../core/format.dart';
import '../core/i18n.dart';
import '../core/theme.dart';

// ------------------------------------------------------------------ buttons

enum BtnKind { primary, secondary, danger, ghost, dangerOutline, gold }

class Btn extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final BtnKind kind;
  final bool expand;
  final bool small;
  final bool busy;
  final IconData? icon;
  const Btn(
    this.label, {
    super.key,
    required this.onTap,
    this.kind = BtnKind.primary,
    this.expand = false,
    this.small = false,
    this.busy = false,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, Color? line) = switch (kind) {
      BtnKind.primary => (C.brand500, Colors.white, null),
      BtnKind.secondary => (Colors.white, C.ink800, C.ink200),
      BtnKind.danger => (C.red600, Colors.white, null),
      BtnKind.ghost => (Colors.transparent, C.ink600, null),
      BtnKind.dangerOutline => (Colors.white, C.red600, C.red200),
      BtnKind.gold => (C.gold400, C.night900, null),
    };
    final enabled = onTap != null && !busy;
    final child = Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: line == null ? BorderSide.none : BorderSide(color: line),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: small ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8) : const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            child: Row(
              mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy) ...[
                  SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: fg)),
                  const SizedBox(width: 8),
                ] else if (icon != null) ...[
                  Icon(icon, size: small ? 16 : 18, color: fg),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: small ? 13 : 14.5, height: 1.25),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: child) : child;
  }
}

/// An inline "Xem tất cả"-style link.
class LinkText extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final Color color;
  final double size;
  const LinkText(this.text, {super.key, required this.onTap, this.color = C.brand600, this.size = 14});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Text(text, style: TextStyle(color: onTap == null ? C.ink300 : color, fontWeight: FontWeight.w600, fontSize: size)),
        ),
      );
}

// ------------------------------------------------------------------- layout

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color borderColor;
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.color, this.borderColor = C.ink100});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: color ?? Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor),
          boxShadow: const [BoxShadow(color: Color(0x0F11121D), blurRadius: 16, offset: Offset(0, 6))],
        ),
        // Ink effects of rows inside need a Material below them.
        child: Material(type: MaterialType.transparency, child: Padding(padding: padding, child: child)),
      );
}

class H1 extends StatelessWidget {
  final String text;
  const H1(this.text, {super.key});
  @override
  Widget build(BuildContext context) =>
      Text(text, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, color: C.ink900, height: 1.25));
}

class H2 extends StatelessWidget {
  final String text;
  const H2(this.text, {super.key});
  @override
  Widget build(BuildContext context) =>
      Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: C.ink900, height: 1.3));
}

/// The home page's uppercase section title under a short bar.
class SectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const SectionTitle(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(width: 32, height: 4, decoration: BoxDecoration(color: C.ink900, borderRadius: BorderRadius.circular(4))),
                const SizedBox(height: 8),
                Text(text.toUpperCase(),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: C.ink900, letterSpacing: 0.4, height: 1.25)),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      );
}

class Muted extends StatelessWidget {
  final String text;
  final double size;
  final TextAlign? align;
  final Color color;
  const Muted(this.text, {super.key, this.size = 13.5, this.align, this.color = C.ink500});
  @override
  Widget build(BuildContext context) => Text(text, textAlign: align, style: TextStyle(fontSize: size, color: color, height: 1.45));
}

/// Pads a page's content away from the edges and the system bars.
class PageList extends StatelessWidget {
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final EdgeInsetsGeometry padding;
  final ScrollController? controller;
  const PageList({
    super.key,
    required this.children,
    this.onRefresh,
    this.padding = const EdgeInsets.fromLTRB(16, 16, 16, 32),
    this.controller,
  });

  @override
  Widget build(BuildContext context) {
    // Not a lazy list: forms keep their state while scrolled out of view, and sections can be scrolled to.
    final view = SingleChildScrollView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: padding,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        ),
      ),
    );
    final refresh = onRefresh;
    return refresh == null ? view : RefreshIndicator(onRefresh: refresh, child: view);
  }
}

// ------------------------------------------------------------------- states

class Loading extends StatelessWidget {
  final double height;
  const Loading({super.key, this.height = 220});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: const Center(child: CircularProgressIndicator(strokeWidth: 3)),
      );
}

class EmptyState extends StatelessWidget {
  final String title;
  final String? description;
  final Widget? action;
  final IconData icon;
  const EmptyState(this.title, {super.key, this.description, this.action, this.icon = Icons.inbox_outlined});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
        child: Column(children: [
          Icon(icon, size: 44, color: C.ink300),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, color: C.ink800)),
          if (description != null) ...[const SizedBox(height: 6), Muted(description!, align: TextAlign.center)],
          if (action != null) ...[const SizedBox(height: 18), action!],
        ]),
      );
}

class LoadError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const LoadError({super.key, required this.message, required this.onRetry});
  @override
  Widget build(BuildContext context) => EmptyState(
        message,
        icon: Icons.cloud_off_outlined,
        action: Btn(tr('Thử lại'), onTap: onRetry, kind: BtnKind.secondary),
      );
}

enum Tone { neutral, brand, success, warning, danger, gold }

(Color, Color) toneColors(Tone t) => switch (t) {
      Tone.neutral => (C.ink100, C.ink600),
      Tone.brand => (C.brand50, C.brand600),
      Tone.success => (C.green50, C.green700),
      Tone.warning => (C.amber50, C.amber700),
      Tone.danger => (C.red50, C.red700),
      Tone.gold => (const Color(0x33FFC94A), C.amber800),
    };

class AppBadge extends StatelessWidget {
  final String text;
  final Tone tone;
  const AppBadge(this.text, {super.key, this.tone = Tone.neutral});
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = toneColors(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(text, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// A message on a soft background: errors, notices, warnings.
class NoteBox extends StatelessWidget {
  final String text;
  final Tone tone;
  const NoteBox(this.text, {super.key, this.tone = Tone.neutral});
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = toneColors(tone);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: TextStyle(color: fg, fontSize: 13.5, height: 1.4)),
    );
  }
}

class ErrorBox extends StatelessWidget {
  final String? message;
  final double top;
  const ErrorBox(this.message, {super.key, this.top = 12});
  @override
  Widget build(BuildContext context) =>
      message == null ? const SizedBox.shrink() : Padding(padding: EdgeInsets.only(top: top), child: NoteBox(message!, tone: Tone.danger));
}

// -------------------------------------------------------------------- media

class NetImage extends StatelessWidget {
  final String? url;
  final double? width, height;
  final BoxFit fit;
  final double radius;
  final Widget? fallback;
  const NetImage(this.url, {super.key, this.width, this.height, this.fit = BoxFit.cover, this.radius = 0, this.fallback});

  @override
  Widget build(BuildContext context) {
    final empty = fallback ?? Container(width: width, height: height, color: C.ink100);
    final u = url;
    final child = u == null || u.isEmpty
        ? empty
        : Image.network(
            Config.mediaUrl(u),
            width: width,
            height: height,
            fit: fit,
            errorBuilder: (_, _, _) => empty,
            loadingBuilder: (_, child, progress) => progress == null ? child : Container(width: width, height: height, color: C.ink100),
          );
    return radius == 0 ? child : ClipRRect(borderRadius: BorderRadius.circular(radius), child: child);
  }
}

class Avatar extends StatelessWidget {
  final String? url;
  final String name;
  final double size;
  final double? radius;
  final Color color;
  const Avatar({super.key, required this.url, required this.name, this.size = 40, this.radius, this.color = C.ink800});

  @override
  Widget build(BuildContext context) => NetImage(
        url,
        width: size,
        height: size,
        radius: radius ?? size / 2,
        fallback: Container(
          width: size,
          height: size,
          color: color,
          alignment: Alignment.center,
          child: Text(initialOf(name), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.4)),
        ),
      );
}

/// "event / pass" in a ticket frame with a torn stub.
class BrandLogo extends StatelessWidget {
  final double size;
  final bool dark;
  const BrandLogo({super.key, this.size = 16, this.dark = false});
  @override
  Widget build(BuildContext context) {
    final frame = dark ? const Color(0xFF5FD3BF) : C.brand500;
    final style = TextStyle(fontSize: size, height: 0.98, fontWeight: FontWeight.w800, color: dark ? Colors.white : C.ink900);
    return Semantics(
      label: 'EventPass',
      excludeSemantics: true,
      child: Container(
        decoration: BoxDecoration(border: Border.all(color: frame, width: size * 0.09), borderRadius: BorderRadius.circular(size * 0.24)),
        child: IntrinsicHeight(
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: size * 0.55, color: frame),
            Padding(
              padding: EdgeInsets.fromLTRB(size * 0.36, size * 0.16, size * 0.42, size * 0.24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [Text('event', style: style), Text('pass', style: style)],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------- form fields

class FieldLabel extends StatelessWidget {
  final String text;
  final bool required;
  const FieldLabel(this.text, {super.key, this.required = false});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text.rich(TextSpan(children: [
          if (required) const TextSpan(text: '* ', style: TextStyle(color: C.red500)),
          TextSpan(text: text),
        ]), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: C.ink700)),
      );
}

/// Labelled text input that owns its controller. [value] seeds it, and replaces the text when it is
/// changed from outside (a form loaded later, a cleared field).
class TextInput extends StatefulWidget {
  final String? label;
  final String value;
  final ValueChanged<String> onChanged;
  final String? hint, helper;
  final bool required, password, enabled, autofocus, showCounter;
  final int? maxLength;
  final int minLines;
  final TextInputType? keyboard;

  /// Keeps only digits (and a leading + with [allowPlus]).
  final bool digits, allowPlus;
  final Iterable<String>? autofill;
  final ValueChanged<String>? onSubmitted;
  final Widget? prefix;
  const TextInput({
    super.key,
    this.label,
    required this.value,
    required this.onChanged,
    this.hint,
    this.helper,
    this.required = false,
    this.password = false,
    this.enabled = true,
    this.autofocus = false,
    this.showCounter = false,
    this.maxLength,
    this.minLines = 1,
    this.keyboard,
    this.digits = false,
    this.allowPlus = false,
    this.autofill,
    this.onSubmitted,
    this.prefix,
  });

  @override
  State<TextInput> createState() => _TextInputState();
}

class _TextInputState extends State<TextInput> {
  late final _controller = TextEditingController(text: widget.value);
  late bool _hidden = widget.password;

  @override
  void didUpdateWidget(TextInput old) {
    super.didUpdateWidget(old);
    if (widget.value != _controller.text) {
      _controller.value = TextEditingValue(text: widget.value, selection: TextSelection.collapsed(offset: widget.value.length));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (w.label != null) FieldLabel(w.label!, required: w.required),
      TextField(
        controller: _controller,
        enabled: w.enabled,
        autofocus: w.autofocus,
        obscureText: _hidden,
        minLines: w.password ? null : w.minLines,
        maxLines: w.minLines > 1 ? null : 1,
        keyboardType: w.keyboard ?? (w.digits ? TextInputType.number : (w.minLines > 1 ? TextInputType.multiline : null)),
        autofillHints: w.enabled ? w.autofill : null,
        autocorrect: !w.password,
        enableSuggestions: !w.password,
        onSubmitted: w.onSubmitted,
        style: TextStyle(fontSize: 14.5, color: w.enabled ? C.ink800 : C.ink500),
        inputFormatters: [
          if (w.digits) FilteringTextInputFormatter.allow(RegExp(w.allowPlus ? r'[\d+]' : r'\d')),
          if (w.maxLength != null) LengthLimitingTextInputFormatter(w.maxLength),
        ],
        onChanged: w.onChanged,
        decoration: InputDecoration(
          hintText: w.hint,
          hintMaxLines: 4,
          prefixIcon: w.prefix,
          suffixIcon: w.password
              ? IconButton(
                  icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20, color: C.ink400),
                  onPressed: () => setState(() => _hidden = !_hidden),
                )
              : null,
        ),
      ),
      if (w.helper != null || (w.showCounter && w.maxLength != null))
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(children: [
            Expanded(child: w.helper == null ? const SizedBox.shrink() : Muted(w.helper!, size: 12, color: C.ink400)),
            if (w.showCounter && w.maxLength != null) Muted('${w.value.length} / ${w.maxLength}', size: 12, color: C.ink400),
          ]),
        ),
    ]);
  }
}

class SelectField<T> extends StatelessWidget {
  final String? label;
  final bool required, enabled;
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;

  /// Long lists (provinces, wards, events) get a searchable sheet.
  final bool searchable;
  final String? helper;
  const SelectField({
    super.key,
    this.label,
    this.required = false,
    this.enabled = true,
    required this.value,
    required this.options,
    required this.onChanged,
    this.searchable = false,
    this.helper,
  });

  @override
  Widget build(BuildContext context) {
    final current = options.where((o) => o.$1 == value).map((o) => o.$2).firstOrNull ?? '';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (label != null) FieldLabel(label!, required: required),
      PickerBox(text: current, icon: Icons.expand_more, enabled: enabled, onTap: () => _open(context)),
      if (helper != null) Padding(padding: const EdgeInsets.only(top: 4), child: Muted(helper!, size: 12, color: C.ink400)),
    ]);
  }

  Future<void> _open(BuildContext context) async {
    final picked = await showModalBottomSheet<(T,)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      builder: (_) => _OptionSheet<T>(title: label, value: value, options: options, searchable: searchable),
    );
    if (picked != null) onChanged(picked.$1);
  }
}

class _OptionSheet<T> extends StatefulWidget {
  final String? title;
  final T value;
  final List<(T, String)> options;
  final bool searchable;
  const _OptionSheet({required this.title, required this.value, required this.options, required this.searchable});
  @override
  State<_OptionSheet<T>> createState() => _OptionSheetState<T>();
}

class _OptionSheetState<T> extends State<_OptionSheet<T>> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final needle = _q.trim().toLowerCase();
    final shown = widget.options.where((o) => needle.isEmpty || o.$2.toLowerCase().contains(needle)).toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (widget.title != null) Padding(padding: const EdgeInsets.fromLTRB(20, 18, 20, 8), child: H2(widget.title!)),
            if (widget.searchable)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TextInput(value: _q, onChanged: (v) => setState(() => _q = v), hint: tr('Tìm kiếm'), prefix: const Icon(Icons.search, size: 20)),
              ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: shown.length,
                itemBuilder: (context, i) {
                  final (v, text) = shown[i];
                  final selected = v == widget.value;
                  return ListTile(
                    dense: true,
                    title: Text(text, style: TextStyle(fontSize: 14.5, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: C.ink800)),
                    trailing: selected ? const Icon(Icons.check, color: C.brand500, size: 20) : null,
                    onTap: () => Navigator.pop(context, (v,)),
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The look shared by everything that opens a picker.
class PickerBox extends StatelessWidget {
  final String text;
  final String? placeholder;
  final IconData icon;
  final bool enabled;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  const PickerBox({super.key, required this.text, this.placeholder, required this.icon, this.enabled = true, required this.onTap, this.onClear});

  @override
  Widget build(BuildContext context) => Material(
        color: enabled ? C.ink50 : C.ink100,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: C.ink200)),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              Expanded(
                child: Text(
                  text.isEmpty ? (placeholder ?? '') : text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14.5, color: text.isEmpty || !enabled ? C.ink400 : C.ink800),
                ),
              ),
              if (onClear != null && text.isNotEmpty)
                GestureDetector(onTap: onClear, child: const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.close, size: 18, color: C.ink400)))
              else
                Icon(icon, size: 19, color: C.ink400),
            ]),
          ),
        ),
      );
}

/// A whole day, as "yyyy-MM-dd" ('' = none).
class DateField extends StatelessWidget {
  final String? label, hint;
  final bool required, clearable;
  final String value;
  final ValueChanged<String> onChanged;
  final DateTime? min, max, initial;
  const DateField({
    super.key,
    this.label,
    this.hint,
    this.required = false,
    this.clearable = false,
    required this.value,
    required this.onChanged,
    this.min,
    this.max,
    this.initial,
  });

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (label != null) FieldLabel(label!, required: required),
        PickerBox(
          text: value.isEmpty ? '' : ymdLabel(value),
          placeholder: hint ?? 'dd/mm/yyyy',
          icon: Icons.calendar_today_outlined,
          onClear: clearable ? () => onChanged('') : null,
          onTap: () async {
            final d = await pickDay(context, value.isEmpty ? initial : DateTime.tryParse(value), min, max);
            if (d != null) onChanged(ymd(d));
          },
        ),
      ]);
}

Future<DateTime?> pickDay(BuildContext context, DateTime? current, DateTime? min, DateTime? max) {
  final first = min ?? DateTime(1900);
  final last = max ?? DateTime(DateTime.now().year + 10, 12, 31);
  var start = current ?? DateTime.now();
  if (start.isBefore(first)) start = first;
  if (start.isAfter(last)) start = last;
  return showDatePicker(context: context, initialDate: start, firstDate: first, lastDate: last);
}

/// A moment in local time.
class DateTimeField extends StatelessWidget {
  final String label;
  final bool required, clearable;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final DateTime? min;
  final String? helper;
  const DateTimeField({
    super.key,
    required this.label,
    this.required = false,
    this.clearable = false,
    required this.value,
    required this.onChanged,
    this.min,
    this.helper,
  });

  @override
  Widget build(BuildContext context) {
    final v = value;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FieldLabel(label, required: required),
      PickerBox(
        text: v == null ? '' : '${hhmm(v)}  ${ymdLabel(ymd(v))}',
        placeholder: tr('Chọn ngày giờ'),
        icon: Icons.schedule,
        onClear: clearable ? () => onChanged(null) : null,
        onTap: () async {
          final day = await pickDay(context, v ?? min, min == null ? null : DateTime(min!.year, min!.month, min!.day), null);
          if (day == null || !context.mounted) return;
          final time = await showTimePicker(context: context, initialTime: v == null ? const TimeOfDay(hour: 19, minute: 0) : TimeOfDay.fromDateTime(v));
          if (time == null) return;
          onChanged(DateTime(day.year, day.month, day.day, time.hour, time.minute));
        },
      ),
      if (helper != null) Padding(padding: const EdgeInsets.only(top: 4), child: Muted(helper!, size: 12, color: C.ink400)),
    ]);
  }
}

/// The soft bar of tabs above lists; scrolls sideways when it doesn't fit.
class Segmented<T> extends StatelessWidget {
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  const Segmented({super.key, required this.value, required this.options, required this.onChanged});

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(color: C.ink100, borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            for (final (v, text) in options)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(v),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: v == value ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                    boxShadow: v == value ? const [BoxShadow(color: Color(0x1411121D), blurRadius: 4, offset: Offset(0, 1))] : null,
                  ),
                  child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: v == value ? C.ink900 : C.ink600)),
                ),
              ),
          ]),
        ),
      );
}

/// Underlined tabs (artist, organizer, memberships).
class LineTabs<T> extends StatelessWidget {
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  const LineTabs({super.key, required this.value, required this.options, required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.ink100))),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (v, text) in options)
              InkWell(
                onTap: () => onChanged(v),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 2, color: v == value ? C.brand500 : Colors.transparent))),
                  child: Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: v == value ? C.brand600 : C.ink500)),
                ),
              ),
          ]),
        ),
      );
}

class PillChip extends StatelessWidget {
  final String text;
  final bool selected;
  final VoidCallback onTap;
  final Color selectedColor;
  const PillChip(this.text, {super.key, required this.selected, required this.onTap, this.selectedColor = C.ink900});
  @override
  Widget build(BuildContext context) => Material(
        color: selected ? selectedColor : Colors.white,
        shape: StadiumBorder(side: BorderSide(color: selected ? selectedColor : C.ink200)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
            child: Text(text, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: selected ? Colors.white : C.ink700)),
          ),
        ),
      );
}

class QuantityStepper extends StatelessWidget {
  final int value, min, max;
  final ValueChanged<int> onChanged;

  /// A per-order minimum jumps straight from 0 to [min] and back.
  const QuantityStepper({super.key, required this.value, this.min = 1, required this.max, required this.onChanged});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        _button(Icons.remove, value > 0 ? () => onChanged(value <= min ? 0 : value - 1) : null, C.ink100, C.ink700),
        SizedBox(
          width: 34,
          child: Text('$value', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: C.ink900)),
        ),
        _button(Icons.add, value < max ? () => onChanged(value == 0 ? (min > max ? max : min) : value + 1) : null, C.brand500, Colors.white),
      ]);

  Widget _button(IconData icon, VoidCallback? onTap, Color bg, Color fg) => Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: SizedBox(width: 36, height: 36, child: Icon(icon, size: 18, color: fg)),
          ),
        ),
      );
}

/// « ‹ 1 2 [3] 4 5 › »
class Pager extends StatelessWidget {
  final int page, pages;
  final ValueChanged<int> onChanged;
  const Pager({super.key, required this.page, required this.pages, required this.onChanged});

  static List<int?> window(int page, int pages) {
    if (pages <= 7) return [for (var i = 1; i <= pages; i++) i];
    final start = (page - 2).clamp(2, pages - 5);
    final end = (start + 4).clamp(2, pages - 1);
    return [1, if (start > 2) null, for (var p = start; p <= end; p++) p, if (end < pages - 1) null, pages];
  }

  @override
  Widget build(BuildContext context) {
    if (pages <= 1) return const SizedBox.shrink();
    Widget cell(Widget child, {int? to, bool active = false}) => Padding(
          padding: const EdgeInsets.all(2),
          child: Material(
            color: active ? C.brand500 : Colors.white,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: to == null || active ? null : () => onChanged(to),
              child: Container(constraints: const BoxConstraints(minWidth: 36, minHeight: 36), alignment: Alignment.center, width: 36, child: child),
            ),
          ),
        );
    Icon arrow(IconData i, bool on) => Icon(i, size: 18, color: on ? C.ink600 : C.ink200);
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Wrap(alignment: WrapAlignment.center, children: [
        cell(arrow(Icons.chevron_left, page > 1), to: page > 1 ? page - 1 : null),
        for (final p in window(page, pages))
          p == null
              ? const SizedBox(width: 18, height: 40, child: Center(child: Text('…')))
              : cell(
                  Text('$p', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: p == page ? Colors.white : C.ink600)),
                  to: p,
                  active: p == page,
                ),
        cell(arrow(Icons.chevron_right, page < pages), to: page < pages ? page + 1 : null),
      ]),
    );
  }
}

/// "label ......... value" rows of tickets, orders and cards.
class InfoLine extends StatelessWidget {
  final String label;
  final String value;
  final Widget? trailing;
  const InfoLine(this.label, this.value, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: C.ink500, fontSize: 13.5)),
          const SizedBox(width: 14),
          Expanded(
            child: Text(value, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600, color: C.ink800, fontSize: 13.5, height: 1.4)),
          ),
          if (trailing != null) trailing!,
        ]),
      );
}

class ProgressLine extends StatelessWidget {
  /// 0..1
  final double value;
  final Color color;
  final double height;
  const ProgressLine(this.value, {super.key, this.color = C.brand400, this.height = 7});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: LinearProgressIndicator(value: value.isFinite ? value.clamp(0.0, 1.0) : 0, minHeight: height, color: color, backgroundColor: C.ink100),
      );
}

// ------------------------------------------------------------------ actions

void toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> confirmDialog(BuildContext context, String message, {String? title, String? ok, bool danger = true}) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Colors.white,
      title: title == null ? null : Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Hủy'))),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(ok ?? tr('Xác nhận'), style: TextStyle(color: danger ? C.red600 : C.brand600, fontWeight: FontWeight.w700)),
        ),
      ],
    ),
  );
  return yes ?? false;
}

/// A bottom sheet with rounded corners that moves up with the keyboard.
Future<T?> showSheet<T>(BuildContext context, WidgetBuilder builder) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(18))),
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 22, 20, 20), child: builder(context)),
        ),
      ),
    );

/// Links written by organizers, artists or the support page: web, mail and phone only.
Future<bool> openUrl(String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || !const {'http', 'https', 'mailto', 'tel'}.contains(uri.scheme)) return false;
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

Future<void> copyText(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) toast(context, tr('Đã sao chép'));
}

extension Gap on num {
  SizedBox get h => SizedBox(height: toDouble());
  SizedBox get w => SizedBox(width: toDouble());
}
