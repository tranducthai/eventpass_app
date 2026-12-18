import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api_client.dart';
import '../core/apis.dart';
import '../core/i18n.dart';
import '../core/query.dart';
import '../core/theme.dart';
import 'ui.dart';

/// Picking and uploading images through event-service (same checks as the web: type and size up front,
/// the server looks again).
mixin UploadMixin<W extends StatefulWidget> on State<W>, QueryMixin<W> {
  bool uploading = false;
  String? uploadError;

  QueryResult<MediaConfig> mediaConfig() => query('media-config', mediaApi.config, staleTime: const Duration(minutes: 30), retries: 0);

  Future<List<XFile>> pickImages({int? limit}) async {
    try {
      final picker = ImagePicker();
      if (limit == 1) {
        final one = await picker.pickImage(source: ImageSource.gallery);
        return [if (one != null) one];
      }
      final many = await picker.pickMultiImage();
      return limit == null ? many : many.take(limit).toList();
    } catch (_) {
      if (mounted) setState(() => uploadError = tr('Không mở được thư viện ảnh — hãy cấp quyền truy cập ảnh cho ứng dụng.'));
      return [];
    }
  }

  /// The public URL, or null with [uploadError] set.
  Future<String?> upload(XFile file, String kind) async {
    setState(() {
      uploading = true;
      uploadError = null;
    });
    try {
      final bytes = await file.readAsBytes();
      final max = queries.peek<MediaConfig>('media-config')?.maxBytes ?? 0;
      if (max > 0 && bytes.length > max) {
        uploadError = tr('Ảnh tối đa {{v0}}MB', {'v0': (max / 1024 / 1024).round()});
        return null;
      }
      return await api.uploadImage(bytes, file.name, kind);
    } catch (e) {
      uploadError = errorText(e, tr('Tải ảnh lên thất bại'));
      return null;
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }
}

/// One image: banner, poster, logo, zone map, avatar.
class ImageField extends StatefulWidget {
  final String label;
  final String? helper;
  final String value, kind;
  final double aspectRatio;
  final BoxFit fit;
  final double? width;
  final bool circle, enabled;
  final ValueChanged<String> onChanged;
  const ImageField({
    super.key,
    required this.label,
    this.helper,
    required this.value,
    required this.kind,
    this.aspectRatio = 16 / 9,
    this.fit = BoxFit.cover,
    this.width,
    this.circle = false,
    this.enabled = true,
    required this.onChanged,
  });
  @override
  State<ImageField> createState() => _ImageFieldState();
}

class _ImageFieldState extends State<ImageField> with QueryMixin, UploadMixin {
  Future<void> _pick() async {
    final files = await pickImages(limit: 1);
    if (files.isEmpty || !mounted) return;
    final url = await upload(files.first, widget.kind);
    if (url != null) widget.onChanged(url);
  }

  @override
  Widget build(BuildContext context) {
    final cfg = mediaConfig();
    final can = widget.enabled && (cfg.data?.enabled ?? false);
    final has = widget.value.isNotEmpty;
    final radius = widget.circle ? 999.0 : 12.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FieldLabel(widget.label),
      SizedBox(
        width: widget.width ?? double.infinity,
        child: AspectRatio(
          aspectRatio: widget.aspectRatio,
          child: Material(
            color: C.ink50,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius), side: const BorderSide(color: C.ink200, width: 1.5)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: can && !uploading ? _pick : null,
              child: Stack(fit: StackFit.expand, children: [
                if (has) NetImage(widget.value, fit: widget.fit),
                if (!has)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.file_upload_outlined, color: C.ink400),
                        4.h,
                        Muted(
                          cfg.isLoading ? tr('Đang tải…') : (can || !widget.enabled ? tr('Tải ảnh lên') : tr('Máy chủ chưa cấu hình nơi lưu ảnh')),
                          size: 12.5,
                          align: TextAlign.center,
                        ),
                      ]),
                    ),
                  ),
                if (uploading) Container(color: const Color(0xB3FFFFFF), alignment: Alignment.center, child: const CircularProgressIndicator(strokeWidth: 3)),
              ]),
            ),
          ),
        ),
      ),
      if (has && widget.enabled)
        Row(children: [
          LinkText(tr('Đổi ảnh'), size: 13, onTap: can && !uploading ? _pick : null),
          14.w,
          LinkText(tr('Xoá'), size: 13, color: C.red600, onTap: () => widget.onChanged('')),
        ]),
      if (uploadError != null) Muted(uploadError!, size: 12, color: C.red600),
      if (widget.helper != null) Padding(padding: const EdgeInsets.only(top: 4), child: Muted(widget.helper!, size: 12, color: C.ink400)),
    ]);
  }
}

/// An event's gallery: add several at once, reorder, remove.
class GalleryField extends StatefulWidget {
  final String label;
  final String? helper;
  final List<String> value;
  final int max;
  final ValueChanged<List<String>> onChanged;
  const GalleryField({super.key, required this.label, this.helper, required this.value, this.max = 10, required this.onChanged});
  @override
  State<GalleryField> createState() => _GalleryFieldState();
}

class _GalleryFieldState extends State<GalleryField> with QueryMixin, UploadMixin {
  Future<void> _add() async {
    final files = await pickImages(limit: widget.max - widget.value.length);
    var urls = widget.value;
    for (final f in files) {
      if (!mounted) return;
      final url = await upload(f, 'content');
      if (url == null) continue;
      urls = [...urls, url];
      widget.onChanged(urls);
    }
  }

  void _move(int from, int by) {
    final next = [...widget.value];
    final item = next.removeAt(from);
    next.insert(from + by, item);
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final can = mediaConfig().data?.enabled ?? false;
    final urls = widget.value;
    Widget small(IconData icon, VoidCallback? onTap, String label, {Color color = Colors.white}) => InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Icon(icon, size: 18, color: onTap == null ? Colors.white30 : color, semanticLabel: label),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FieldLabel('${widget.label} (${urls.length}/${widget.max})'),
      GridView.count(
        crossAxisCount: 3,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final (i, url) in urls.indexed)
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Stack(fit: StackFit.expand, children: [
                NetImage(url),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Material(
                    color: Colors.black54,
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      small(Icons.arrow_back, i == 0 ? null : () => _move(i, -1), tr('Lên trước')),
                      small(Icons.arrow_forward, i == urls.length - 1 ? null : () => _move(i, 1), tr('Ra sau')),
                      small(Icons.delete_outline, () => widget.onChanged([...urls]..removeAt(i)), tr('Xoá'), color: C.red200),
                    ]),
                  ),
                ),
              ]),
            ),
          if (urls.length < widget.max)
            Material(
              color: C.ink50,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: C.ink200)),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: can && !uploading ? _add : null,
                child: Center(
                  child: uploading
                      ? const CircularProgressIndicator(strokeWidth: 3)
                      : Column(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.add_photo_alternate_outlined, color: C.ink400),
                          Muted(can ? tr('Thêm ảnh') : tr('Máy chủ chưa cấu hình nơi lưu ảnh'), size: 11.5, align: TextAlign.center),
                        ]),
                ),
              ),
            ),
        ],
      ),
      if (uploadError != null) Muted(uploadError!, size: 12, color: C.red600),
      if (widget.helper != null) Padding(padding: const EdgeInsets.only(top: 4), child: Muted(widget.helper!, size: 12, color: C.ink400)),
    ]);
  }
}
