# 버전 관리와 배포

## 버전

`VERSION`의 첫 버전은 `0.1.0`이다. 기능 업데이트는 가운데 숫자를 올리고 마지막 숫자를 0으로 되돌린다. 예를 들어 `0.1.3 → 0.2.0`이다. 버그 수정만 포함하면 마지막 숫자를 올린다. 예를 들어 `0.1.0 → 0.1.1`이다. 빌드 스크립트는 `VERSION`을 앱 표시 버전, 숫자 번들 버전, 설치 패키지 버전에 반영한다. 릴리스 커밋에는 `v0.1.0` 형식의 Git 태그를 붙인다.

## 설치 패키지 빌드

`./test.sh`로 포인트 크기, 아홉 기준점, 이전 설정 호환성 및 업데이트 릴리스 선택을 확인한다. `./package.sh`는 Apple Silicon과 Intel을 포함하는 유니버설 앱, macOS 13 이상에서 `/Applications`에 설치하는 `.pkg`, SHA-256 검증 파일을 생성한다. 패키지 식별자와 앱 번들 식별자를 유지해 기존 앱별 설정을 계속 사용한다. 현재 설치기는 기존 `/Applications/창 배치.app`을 같은 번들 식별자로 확인한 후, 이름이 바뀐 `/Applications/Window Defaults.app` 위치에 이어서 설치한다. 앱 내 업데이트는 같은 번들 식별자와 위치에서 기존 앱 번들의 파일을 제자리에서 바꾸는 업데이트 전용 패키지를 사용한다. 적용 후 앱의 코드 서명을 재검증한다. 업데이트 전용 패키지는 새 설치에 사용하지 않는다. 리소스 파일을 없애는 릴리스에서는, 설치 후 파일이 남아 서명 검증이 실패할 수 있으므로 구버전에서의 업그레이드를 별도로 확인한다. 수동 클린 설치용 `-Clean.pkg`는 대상을 확인하고 현재 사용자의 이 앱 손쉬운 사용 권한만 초기화한 뒤 교체한다. 권한의 연속성을 위해 같은 코드 서명 요구 사항을 유지해야 한다. 0.4.0 비공개 빌드부터 같은 Apple Development ID를 `WINDOW_DEFAULTS_APP_IDENTITY`에 지정하고 `WINDOW_DEFAULTS_DEVELOPMENT_SIGNING=1`로 빌드한다. 이전 임시 서명 버전에서 넘어갈 때 권한 재승인이 필요할 수 있다. 앱 내 업데이트는 서명된 앱의 현재 지정 요건으로 새 앱의 서명을 검증한다. Apple Development 빌드에서 공개 Developer ID 빌드로 전환할 때는 새 서명 승인과 권한 승계를 실기기에서 확인한다.

## 외부 배포 계획

1. 비공개 소스 저장소에서 버전과 변경 사항을 검토한다. macOS 13과 최신 버전에서 설치 및 덮어쓰기, 로그인 자동 실행, Safari·Chrome의 새 창과 단축키, Retina와 외장 모니터를 확인한다. 두 CPU 아키텍처에서 실제 실행도 확인한다.
2. Apple Developer ID Application과 Developer ID Installer 인증서를 준비하고, 배포용 Mac의 키체인에 notarization 프로필을 저장한다. 아래 변수는 실행 환경에서 설정하고 인증서나 자격 증명은 Git에 저장하지 않는다.
3. 서명 및 공증 후 패키지와 SHA-256을 권한이 없는 테스트 계정에서 다운로드해 설치한다. 검토가 끝나면 소스 저장소는 비공개로 유지하면서 배포용 저장소나 다운로드 페이지에 설치 파일과 변경 내역을 게시한다.
4. 비공개 배포에서는 버전 태그에 설치 파일과 검증 파일을 첨부해 정식 릴리스를 게시한다. 앱은 GitHub CLI로 접근 가능한 최신 정식 릴리스의 SHA-256 다이제스트를 확인한다. 배포 파일 이름은 `WindowDefaults-<VERSION>.pkg`로 유지한다. 공개 배포 때는 인증이 필요한 비공개 경로를 공개 업데이트 경로로 전환하고 Developer ID 서명·공증을 적용한다.

```bash
WINDOW_DEFAULTS_APP_IDENTITY='Developer ID Application: …' \
WINDOW_DEFAULTS_INSTALLER_IDENTITY='Developer ID Installer: …' \
WINDOW_DEFAULTS_NOTARY_PROFILE='window-defaults' \
./package.sh
```

공증 프로필을 지정하면 스크립트가 공증을 요청하고 승인 티켓을 설치 파일에 첨부한다. 로컬 기본 빌드는 앱에 임시 서명을 하고 설치 파일은 Developer ID 서명과 공증 없이 생성한다. [Apple Developer ID 및 공증 안내](https://developer.apple.com/developer-id/)

## 변경 사항 안내

버전을 올릴 때 `Resources/ReleaseNotes.json`에 새 버전의 변경 사항을 추가하고 한국어와 일본어 문자열도 함께 업데이트한다. 비공개 GitHub 릴리스 본문에도 한국어·영어·일본어 변경 내역을 넣는다. 일반 패키지는 업데이트 안내를, 클린 설치 패키지는 건너뛸 수 있는 첫 실행 튜토리얼을 표시한다.
