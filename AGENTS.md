# AGENTS.md — LoadGlow

CPU·메모리·AI(Claude, Codex) 사용량을 보여주는 macOS 메뉴바 앱. 많이 쓸수록 아이콘에 색이 찬다.
Swift + SwiftUI `MenuBarExtra`, SwiftPM. 외부 의존성은 업데이트용 Sparkle 하나뿐이다. 사용자 문서: `README.md`(영어), `README.ko.md`, `README.ja.md`. 내용을 바꾸면 셋 다 고친다.

## 규칙

- **이 파일은 150줄 이하로만 작성한다.** 넘으면 코드나 README에서 이미 드러나는 내용부터 지운다. 규칙 섹션은 지우지 않는다.
- **커밋·푸시할 때 커밋 메시지에 `Co-Authored-By`를 넣지 않는다.**

## 명령

```sh
swift test                  # 테스트
./build-app.sh              # build/LoadGlow.app 생성 (릴리즈 빌드 + ad-hoc 서명)
open build/LoadGlow.app     # 실행
./release.sh                # 배포용 build/release/{LoadGlow.dmg,appcast.xml} 생성 (유니버설 + Developer ID 서명 + 공증)
```

- 실행 중인 앱은 저절로 바뀌지 않는다. 빌드 뒤 앱을 종료하고 다시 연다.
- `swift run`은 앱 번들이 없어 로그인할 때 자동 실행이 동작하지 않는다. 화면 확인은 `.app`으로 한다.
- 프로젝트 폴더를 옮기면 `.build`에 이전 절대 경로가 남아 빌드가 깨질 수 있다. `.build`를 지우고 다시 빌드한다.

## 구조 (`Sources/LoadGlow/`)

| 파일 | 역할 |
|---|---|
| `App.swift` | 앱 진입점, 메뉴바 이미지 그리기(`menuBarImage`), 색, 팝오버 틀(`Panel`), 자동 실행 |
| `SystemStats.swift` | 전체 CPU·메모리. 2초마다 |
| `AppRanking.swift` | 앱별 CPU·메모리 상위 5개, 앱 종료. 팝오버가 열려 있을 때만 측정 |
| `AppLists.swift` | 상위 5개 목록 화면 |
| `AgentLogs.swift` | Claude·Codex 세션 로그에서 토큰 집계. 3초마다 |
| `AIAccount.swift` | CLI 실행, 로그인 상태, 한도 사용률, 연결·해제 |
| `AccountRow.swift` | AI별 계정·한도·세션 화면 |
| `AIIcon.swift` | AI별 아이콘과 색 |
| `Updater.swift` | Sparkle로 새 버전 확인·설치. 하루에 한 번 |
| `InstallerCleanup.swift` | 설치 뒤 처음 실행할 때 열려 있는 LoadGlow DMG를 휴지통으로 옮길지 묻기 |
| `Localized.swift` | 표시 언어 고르기, 문구 찾기(`localized`) |
| `Style.swift` | 번지는 색(`Stain`), 버튼(`QuietButton`), 행 강조 |

다운로드 페이지(GitHub Pages)는 `docs/{index,ko/index,ja/index}.html`이고 `docs/page.css`·`page.js`를 함께 쓴다. 문구나 구조를 바꾸면 셋 다 고친다. 스크린샷은 README와 같은 파일이다.

화면 문구는 `Localization/{en,ko,ja}.lproj/Localizable.strings`, 앱 아이콘은 `AppIcon.icns`, DMG 창의 배경과 배치는 `Installer/`(`DS_Store`는 Python `ds_store`로 만든 파일. 볼륨 이름 `LoadGlow`와 파일 이름이 바뀌면 다시 만든다), `Info.plist`는 `build-app.sh` 안에 있다.

## 정한 동작

- 언어: Mac의 **첫 번째** 언어가 한국어면 한국어, 일본어면 일본어, 나머지는 모두 영어다.
  화면 문구는 코드에 `localized("영어 문구")`로 쓰고 세 언어 파일에 모두 넣는다. 빠뜨리면 `LocalizationTests`가 실패한다.
- 앱별 CPU는 활성 상태 보기와 같이 코어 하나가 100%다. 메뉴바 CPU는 전체 코어 기준 0~100%다.
- 메뉴바의 AI %는 사용자가 고른 한도(5시간 또는 주간, 기본 주간)의 사용률이다. **AI별로 따로 고른다.**
  선택 버튼은 두 한도가 모두 있을 때만 보여준다. 고른 한도가 없는 계정이면 있는 한도를 표시한다. Codex 주간은 7일 이상인 한도 중 가장 긴 것(무료 요금제는 30일)이다.
- **로그인은 앱 전용이다.** `~/Library/Application Support/LoadGlow/{claude,codex}`를 `CLAUDE_CONFIG_DIR`·`CODEX_HOME`으로 넘긴다.
  사용자의 `~/.claude*`·`~/.codex` 로그인은 읽거나 바꾸지 않는다. 그 폴더에서는 세션 로그만 읽는다.
- **앱에서 로그인을 직접 실행하지 않는다.** Anthropic은 다른 앱이 Claude 로그인을 제공하는 것을 금지한다. 명령만 복사해 주고 사용자가 터미널에서 실행한다.
- 메뉴바 항목은 하나씩 끌 수 있다(기본은 모두 켬). 모두 꺼도 팝오버를 열 수 있게 칩 아이콘은 남긴다.
  AI 토글은 연결된 AI만 보여준다.
- AI 아이콘(토큰 더미)의 켜진 개수와 세션 행의 번짐은 **최근 1분 토큰** 기준이다. 한도 %나 누적 토큰이 아니다.
  눈금은 로그 단위로 500 이하 0, 5만 이상 1이다(`tokenActivity`).
- 토큰은 입력 + 출력 + 캐시 쓰기다. 캐시 읽기는 뺀다. 단위는 k, m으로 표시한다.
- 색: CPU 분홍, 메모리 파랑, Claude `#D97757`, Codex 흑백. 꺼진 토큰은 같은 색으로 흐리게.
- **Claude와 OpenAI 로고, 비슷한 모양은 쓰지 않는다.** 색을 그대로 써도 두 회사의 허락이 필요하다. 직접 그린 토큰 더미(`TokenStack`)를 쓰고 Claude와 Codex는 색으로 구분한다. 팝오버에서는 모두 켜진 모양이다.
- 팝오버는 처음 열 때만 스피너를 보여준다. 다시 열면 이전 목록을 두고 새 값으로 바꾼다.
- 마우스가 목록 위에 있으면 순서를 고정한다. 잘못된 앱을 종료하지 않게 하려는 것이다.
- LoadGlow 자신과 `/System/Library/` 아래의 앱(Finder, Dock 등)은 목록에서 뺀다.

## 배포

- `build-app.sh`의 `version`만 올리고 `./release.sh`를 실행한다. 마지막에 출력되는 `gh release create` 명령으로 DMG와 `appcast.xml`을 **함께** 올린다. `appcast.xml`이 빠지면 설치된 앱의 업데이트 확인이 실패한다.
- Homebrew cask(`Casks/loadglow.rb`)의 버전과 SHA-256은 `release.sh`가 고친다. 릴리스를 올리기 직전에 커밋하고 푸시한다. 올린 DMG를 바꾸면 SHA-256이 달라져 brew 설치가 실패한다.
- 업데이트 서명 개인 키는 이 Mac의 키체인에 있다(Sparkle 계정 이름 `loadglow`). 공개 키는 `Info.plist`의 `SUPublicEDKey`다. 바꾸면 안 된다.

## 함정

- 팝오버 폭은 330pt로 고정이라 긴 번역은 잘린다. 문구를 바꾸면 `<앱 실행 파일> -AppleLanguages '(ja-JP)'`처럼 언어별로 띄워 확인한다.
- 메뉴바 이미지는 AppKit으로 그린다. `ImageRenderer`는 앱 시작 중에 쓰면 크래시가 난다.
- 메뉴바 항목이 넓으면 노치 뒤로 숨어 앱이 꺼진 것처럼 보인다. 그래서 항목이 4개 이상이면 두 줄로 그린다.
  아이콘과 글자는 항목이 적을수록 크게 그린다. 3개일 때(181pt)가 가장 넓으니 더 키우면 노치에 가려지는지 확인한다.
- 팝오버에서 `onAppear`/`onDisappear`로 켜고 끄는 상태를 두면 다시 열 때 꺼진 채 남을 수 있다.
- 로그 폴더 전체를 훑는 것은 느리다. 30초에 한 번만 하고, 그 사이에는 이미 아는 파일만 확인한다.
- Claude·Codex 로그 형식은 공식 지원 대상이 아니라 바뀔 수 있다. 해석하지 못하면 0이 아니라 "토큰을 읽을 수 없음"(`Tokens unreadable`)으로 표시한다.
- Claude의 5시간 한도는 `/usage`에 `Current session`으로 나온다. 이 줄이 아예 없는 계정도 있다(Max에서 확인).
- Finder에서 연 앱에는 셸의 `PATH`가 없다. CLI는 `AI.toolFolders`에서 찾는다.
  여러 개 설치돼 있을 수 있고, 옛 Claude Code(2.0.75에서 확인)는 `auth status --json`이 없다. 답하지 못하면 다음 설치본을 쓴다.
- CLI 출력은 파이프가 아니라 임시 파일로 받는다. CLI가 띄운 프로세스가 남으면 파이프가 닫히지 않아 갱신이 영원히 멈춘다.
- 사용량을 못 읽으면 이전 값을 유지하고 1, 2, 4, 8분 뒤 다시 읽는다. 5번 연속 실패하면 `–`로 표시한다.
- `codex app-server`는 입력이 닫히면 끝난다. 답이 올 때까지 열어 두고, `F_SETNOSIGPIPE`를 유지한다.
- 앱 소유자를 찾는 `responsibility_get_pid_responsible_for_pid`는 비공개 API다. App Store에는 낼 수 없다.

## 테스트할 때

- 연결 시험은 가짜 `claude`·`codex`를 둔 임시 홈으로 실행한다:
  `CFFIXED_USER_HOME=<임시 홈> build/LoadGlow.app/Contents/MacOS/LoadGlow` (가짜 실행 파일은 `<임시 홈>/.local/bin/`)
- `testLiveReadsArePlausible`은 이 Mac의 실제 CPU·메모리 값을 읽는다.
- Codex 토큰 집계는 공개 소스의 형식으로 만든 예시로만 확인했다. 실제 세션으로는 아직 확인하지 않았다.
