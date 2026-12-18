import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/i18n.dart';
import '../core/models.dart';
import '../core/theme.dart';
import '../widgets/ui.dart';

// The waiting-room screens of the event page: the line itself, "your turn", the countdown while choosing
// tickets, and "sold out" (web: components/events/WaitingRoomScreen.tsx).

Duration _left(DateTime until, DateTime now) {
  final d = until.difference(now);
  return d.isNegative ? Duration.zero : d;
}

const _mono = TextStyle(fontFeatures: [FontFeature.tabularFigures()], fontWeight: FontWeight.w800);

class WaitingRoomQueue extends StatelessWidget {
  final String eventTitle;
  final WaitingRoomStatus status;

  /// First position seen in this stay: where the progress bar starts.
  final int? startPosition;
  final DateTime now;
  final bool leaving;
  final VoidCallback onLeave;
  const WaitingRoomQueue({
    super.key,
    required this.eventTitle,
    required this.status,
    required this.startPosition,
    required this.now,
    required this.leaving,
    required this.onLeave,
  });

  @override
  Widget build(BuildContext context) {
    final opens = status.salesStartAt;
    final beforeSale = opens != null && now.isBefore(opens);
    final start = startPosition ?? 0;
    final progress = start > 1 ? (start - status.position) / (start - 1) : 0.0;
    final eta = status.etaSeconds;
    return PageList(padding: const EdgeInsets.fromLTRB(20, 32, 20, 32), children: [
      Muted(eventTitle, align: TextAlign.center, size: 14),
      18.h,
      AppCard(
        padding: const EdgeInsets.all(26),
        child: Column(children: [
          Text(beforeSale ? tr('Bạn đã ở trong phòng chờ') : tr('Bạn đang trong hàng chờ'),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: C.ink900)),
          22.h,
          Muted(tr('Vị trí của bạn').toUpperCase(), size: 12),
          Text('#${formatNumber(status.position)}', style: _mono.copyWith(fontSize: 50, color: C.brand600, height: 1.3)),
          if (status.queueLength != null) Muted(tr('trong {{count}} người đang chờ', {'count': formatNumber(status.queueLength!)})),
          22.h,
          if (beforeSale) _countdown(_left(opens, now)) else ...[
            ProgressLine(progress, color: C.brand500, height: 10),
            if (eta != null && eta > 0) ...[
              12.h,
              Text(tr('Chờ khoảng {{minutes}} phút', {'minutes': (eta / 60).round().clamp(1, 100000)}),
                  style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink800)),
            ],
          ],
        ]),
      ),
      12.h,
      Muted(tr('Giữ màn hình này mở để không mất vị trí trong hàng.'), size: 12.5, align: TextAlign.center),
      16.h,
      Btn(tr('Rời hàng chờ'), kind: BtnKind.secondary, expand: true, busy: leaving, onTap: onLeave),
    ]);
  }

  Widget _countdown(Duration d) {
    Widget part(int v, String label, Color color) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: Column(children: [
            Container(
              width: 70,
              padding: const EdgeInsets.symmetric(vertical: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: C.night900, borderRadius: BorderRadius.circular(12)),
              child: Text(pad2(v), style: _mono.copyWith(fontSize: 27, color: color)),
            ),
            4.h,
            Muted(label, size: 12),
          ]),
        );
    return Column(children: [
      Text(tr('Mở bán sau'), style: const TextStyle(fontWeight: FontWeight.w700, color: C.ink800)),
      12.h,
      FittedBox(
        child: Row(children: [
          part(d.inHours, tr('giờ'), Colors.white),
          part(d.inMinutes % 60, tr('phút'), Colors.white),
          part(d.inSeconds % 60, tr('giây'), C.gold400),
        ]),
      ),
    ]);
  }
}

class WaitingRoomYourTurn extends StatelessWidget {
  final DateTime turnEndsAt, now;
  final VoidCallback onContinue;
  const WaitingRoomYourTurn({super.key, required this.turnEndsAt, required this.now, required this.onContinue});
  @override
  Widget build(BuildContext context) => Container(
        color: C.night900,
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            width: 110,
            height: 110,
            decoration: BoxDecoration(color: C.night700, shape: BoxShape.circle, border: Border.all(color: const Color(0x1AFFC94A), width: 10)),
            child: const Icon(Icons.confirmation_number_outlined, size: 48, color: C.gold400),
          ),
          26.h,
          Text(tr('Đến lượt bạn rồi!'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800, color: Colors.white)),
          10.h,
          Text(tr('Bạn có {{minutes}} phút để giữ vé.', {'minutes': (_left(turnEndsAt, now).inSeconds / 60).ceil().clamp(1, 1000)}),
              textAlign: TextAlign.center, style: const TextStyle(color: C.ink200, fontSize: 15)),
          26.h,
          Btn(tr('Chọn vé ngay'), kind: BtnKind.gold, expand: true, onTap: onContinue),
        ]),
      );
}

/// Stays on top of the page while the admitted buyer chooses tickets.
class WaitingRoomTurnBar extends StatelessWidget {
  final DateTime turnEndsAt, now;
  const WaitingRoomTurnBar({super.key, required this.turnEndsAt, required this.now});
  @override
  Widget build(BuildContext context) {
    final d = _left(turnEndsAt, now);
    return Container(
      color: C.gold400,
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text(tr('Lượt của bạn còn'), style: const TextStyle(fontWeight: FontWeight.w600, color: C.night900)),
        10.w,
        Text('${pad2(d.inMinutes)}:${pad2(d.inSeconds % 60)}', style: _mono.copyWith(fontSize: 17, color: C.night900)),
      ]),
    );
  }
}

class WaitingRoomSoldOut extends StatelessWidget {
  final VoidCallback onBrowse;
  const WaitingRoomSoldOut({super.key, required this.onBrowse});
  @override
  Widget build(BuildContext context) => Center(
        child: EmptyState(
          tr('Sự kiện đã bán hết vé'),
          description: tr('Hàng chờ đã đóng.'),
          icon: Icons.confirmation_number_outlined,
          action: Btn(tr('Xem sự kiện khác'), onTap: onBrowse),
        ),
      );
}
