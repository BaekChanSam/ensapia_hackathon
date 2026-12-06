import 'dart:math' as math;

import '../exposure.dart';
import '../models.dart';
import '../scan_import.dart';
import 'stage.dart';

/// 화면이 보여 주는 데이터 한 벌. 함께 넣은 가상 조직이거나, 사용자가 올린 드라이브 스캔입니다.
class Dataset {
  const Dataset({required this.data, required this.layout, this.report});

  /// 드라이브 스캔을 화면용으로 바꿉니다. 무대는 [kit] 의 블록 그림을 자료 수만큼 줄 세워 만듭니다.
  factory Dataset.fromScan(ScanImport scan, StageKit kit) => Dataset(
    data: scan.data,
    layout: stageFor(scan.data, kit),
    report: scan.report,
  );

  final OrgData data;
  final StageLayout layout;

  /// 스캔을 읽은 결과. 가상 조직이면 null.
  final ImportReport? report;

  bool get isScan => report != null;
}

/// 무대에 세우는 블록 수의 상한. 자료가 더 많으면 민감한 순서로 이만큼만 세웁니다.
const stageCapacity = 96;

/// 자료를 블록으로 세운 무대. 가상 조직의 무대(render_stage.py)와 같은 규칙입니다:
/// 민감한 자료일수록 앞줄, 높이는 레코드 수(로그 눈금), 개인정보가 없으면 납작한 블록.
StageLayout stageFor(OrgData data, StageKit kit) {
  final most = data.resources.fold<int>(0, (m, r) => math.max(m, r.records));
  final top = kit.heights.length - 2; // 0번은 납작한 블록, 1번부터가 높이 단계
  int level(String id) {
    final r = data.resource(id);
    if (!r.hasPii) return 0;
    if (most == 0) return 1;
    return 1 + (top * math.log(r.records + 1) / math.log(most + 1)).round();
  }

  final order = [...data.resources]
    ..sort((a, b) {
      final g = gradeFor(a.piiTypes).index
          .compareTo(gradeFor(b.piiTypes).index);
      if (g != 0) return g;
      final r = b.records.compareTo(a.records);
      return r != 0 ? r : a.name.compareTo(b.name);
    });
  return StageLayout.fromKit(
    kit,
    [for (final r in order.take(stageCapacity)) r.id],
    level,
    (id) => gradeFor(data.resource(id).piiTypes).index,
  );
}
