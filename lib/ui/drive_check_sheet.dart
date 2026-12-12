import 'package:flutter/material.dart';

import '../platform/open_url.dart';
import 'common.dart';
import 'theme.dart';

/// 내 구글 드라이브를 점검하고 그 결과를 올리는 창.
///
/// 점검은 구글 쪽에서 돌기 때문에 새 창으로 엽니다. 결과는 파일로 내려받아 여기에 올립니다.
/// Riscope 는 구글 계정에 직접 접근하지 않고, 올린 파일도 브라우저 안에서만 읽습니다.
class DriveCheckSheet extends StatelessWidget {
  const DriveCheckSheet({
    super.key,
    required this.url,
    required this.onUpload,
    this.open = openUrl,
  });

  /// 점검 프로그램(웹 앱)의 주소.
  final String url;

  /// 결과 파일을 고르는 창을 엽니다.
  final VoidCallback onUpload;

  final void Function(String url) open;

  @override
  Widget build(BuildContext context) {
    return Sheet(
      title: '내 드라이브 점검하기',
      closeLabel: '닫기',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KText(
            '점검이 끝나면 결과 파일을 내려받습니다. 그 파일을 여기에 올리면 내 드라이브로 계산한 결과가 나옵니다.',
            style: tsSub,
          ),
          const SheetLabel('먼저 드라이브를 점검합니다'),
          KText(
            '새 창에서 구글 계정으로 로그인하고 허용을 누르면 바로 시작합니다. '
            '파일 이름, 그 파일을 누가 볼 수 있는지, 표의 맨 윗줄 제목만 읽습니다. '
            '원래 있던 파일은 고치지 않습니다.',
            style: tsSub,
          ),
          const SizedBox(height: 14),
          PrimaryButton('드라이브 점검 시작', onPressed: () => open(url)),
          const SizedBox(height: 22),
          const Divider(),
          const SheetLabel('그다음 받은 결과 파일을 올립니다'),
          KText('올린 파일은 이 브라우저 안에서만 읽고 서버로 보내지 않습니다.', style: tsSub),
          const SizedBox(height: 14),
          QuietButton(
            '받은 결과 파일 올리기',
            onPressed: () {
              Navigator.pop(context);
              onUpload();
            },
          ),
          const SizedBox(height: 24),
          KText(
            '점검 프로그램은 아직 구글의 심사를 받기 전이라, 처음 허용할 때 확인되지 않은 앱이라는 안내가 나올 수 있습니다. '
            '무엇을 읽는지는 저장소의 scan 폴더에 코드로 공개되어 있습니다.',
            style: tsCaption.copyWith(color: inkFaint),
          ),
        ],
      ),
    );
  }
}
