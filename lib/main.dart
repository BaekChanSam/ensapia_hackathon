import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'models.dart';
import 'platform/file_pick.dart';
import 'scan_import.dart';
import 'ui/app_shell.dart';
import 'ui/dataset.dart';
import 'ui/stage.dart';
import 'ui/theme.dart';

void main() => runApp(const RiscopeApp());

class RiscopeApp extends StatelessWidget {
  const RiscopeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Riscope',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const _Loader(),
    );
  }
}

/// 가상 조직 데이터와 3D 무대의 블록 자리를 읽은 뒤 화면을 보여 줍니다.
/// 사용자가 드라이브 스캔 파일을 올리면 그 데이터로 화면 전체를 바꿉니다.
class _Loader extends StatefulWidget {
  const _Loader();

  @override
  State<_Loader> createState() => _LoaderState();
}

class _LoaderState extends State<_Loader> {
  late final Future<Dataset> _sample = _loadSample();
  Dataset? _scan;

  /// 스캔 데이터의 무대를 세울 블록 그림 묶음.
  late final StageKit _kit;

  /// 주소(?scan=example)로 연 스캔이면 주소의 다른 옵션도 따릅니다.
  bool _scanFromUrl = false;
  final _options = LaunchOptions.fromUri(Uri.base);

  Future<Dataset> _loadSample() async {
    final org = await rootBundle.loadString('assets/data/org.json');
    final tiles = await rootBundle.loadString('assets/stage/tiles.json');
    final kit = await rootBundle.loadString('assets/stage/kit.json');
    _kit = StageKit.fromJson(jsonDecode(kit) as Map<String, dynamic>);
    final sample = Dataset(
      data: OrgData.fromJson(jsonDecode(org) as Map<String, dynamic>),
      layout: StageLayout.fromJson(jsonDecode(tiles) as Map<String, dynamic>),
    );
    // 시연용: ?scan=example 이면 함께 넣은 예시 스캔 파일로 시작합니다.
    if (Uri.base.queryParameters['scan'] == 'example') {
      _scan = await _example();
      _scanFromUrl = true;
    }
    return sample;
  }

  /// 함께 넣은 예시 스캔 파일. 가상의 학원 드라이브를 스캔 스크립트에 통과시켜 만든 것입니다.
  Future<Dataset> _example() async {
    final text = await rootBundle.loadString('assets/data/scan_example.json');
    return Dataset.fromScan(readScanText(text), _kit);
  }

  Future<void> _useExample() async {
    final scan = await _example();
    if (mounted) {
      setState(() {
        _scan = scan;
        _scanFromUrl = false;
      });
    }
  }

  Future<void> _pickScan() async {
    final text = await pickTextFile();
    if (text == null || !mounted) return;
    try {
      final scan = Dataset.fromScan(readScanText(text), _kit);
      setState(() {
        _scan = scan;
        _scanFromUrl = false;
      });
    } catch (e) {
      if (!mounted) return;
      final why = e is FormatException ? e.message : '파일 내용을 읽지 못했습니다.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('스캔 파일을 열지 못했습니다. $why')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Dataset>(
      future: _sample,
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(
            body: Center(child: Text('데이터 파일을 읽지 못했습니다.\n${snap.error}')),
          );
        }
        if (!snap.hasData) return const Scaffold(body: SizedBox());
        final shown = _scan ?? snap.data!;
        return AppShell(
          // 데이터가 바뀌면 고른 계정, 회수한 권한을 모두 처음부터 다시 셉니다.
          key: ObjectKey(shown),
          data: shown.data,
          layout: shown.layout,
          report: shown.report,
          options: _scan == null || _scanFromUrl
              ? _options
              : const LaunchOptions(),
          onPickScan: _pickScan,
          onExampleScan: _scan == null ? _useExample : null,
          onUseSample: _scan == null
              ? null
              : () => setState(() => _scan = null),
        );
      },
    );
  }
}
