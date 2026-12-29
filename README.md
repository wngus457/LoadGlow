# LoadGlow

CPU, 메모리, AI 사용량을 한눈에 보여주는 macOS 메뉴바 앱입니다. 많이 쓸수록 메뉴바 아이콘 가운데서 색이 번집니다.

## 기능

**메뉴바**

- CPU와 메모리 사용률을 2초마다 표시합니다.
- 연결된 Claude와 Codex의 한도 사용률을 표시합니다.
- CPU와 메모리 아이콘은 사용률이 높을수록, AI 아이콘은 최근 1분 동안 토큰을 많이 쓸수록 색이 번집니다.

**메뉴바를 클릭하면**

- CPU와 메모리를 많이 쓰는 앱을 5개씩 보여주고, 바로 종료할 수 있습니다. 5초 안에 종료되지 않으면 강제 종료 버튼이 나옵니다.
- 최근 5분 안에 쓴 Claude Code와 Codex 세션의 최근 1분 토큰과 누적 토큰을 보여줍니다.
- Claude와 Codex 계정을 웹 로그인으로 연결하거나 해제합니다.
- Mac에 로그인할 때 자동으로 실행되게 할 수 있습니다.

## 필요한 것

- macOS 13 이상 (macOS 15.1, Apple Silicon에서 확인)
- 빌드: Xcode 15 이상 (16.2에서 확인)
- AI 사용량(선택): [Claude Code](https://code.claude.com/docs) 또는 [Codex CLI](https://github.com/openai/codex)

## 설치

```sh
git clone https://github.com/wngus457/LoadGlow.git
cd LoadGlow
./build-app.sh
open build/LoadGlow.app
```

계속 쓰려면 `build/LoadGlow.app`을 응용 프로그램 폴더로 옮긴 뒤 실행하세요. 직접 빌드한 Mac에서 쓰는 용도로만 서명되므로, 다른 Mac에 복사하면 macOS가 실행을 막을 수 있습니다.

## 숫자 읽는 법

| 표시 | 뜻 |
|---|---|
| 메뉴바 CPU | 전체 코어 기준 사용률 (0~100%) |
| 앱 목록의 CPU | 코어 하나가 100%. 활성 상태 보기와 같으며 100%를 넘을 수 있음 |
| 메뉴바 Claude | 주간 한도 사용률 (모든 모델) |
| 메뉴바 Codex | 가장 긴 한도의 사용률. 유료 요금제는 1주, 무료 요금제는 30일 |
| 최근 1분 | 그 세션이 최근 1분 동안 쓴 토큰 |
| 누적 | 그 세션이 시작된 뒤 쓴 토큰 |

토큰은 입력, 출력, 캐시 쓰기를 더한 값입니다. 캐시 읽기는 빼므로 다른 도구의 숫자보다 작을 수 있습니다.

## 알아둘 점

- **연결 해제를 누르면 터미널의 Claude Code나 Codex도 로그아웃됩니다.** LoadGlow는 따로 로그인 정보를 저장하지 않고 두 도구의 로그인을 그대로 씁니다.
- 토큰은 AI의 응답이 기록될 때 늘어납니다. 긴 답변을 만드는 동안에는 바로 바뀌지 않습니다.
- 새로 시작한 세션은 최대 30초 뒤에 나타납니다.
- 토큰은 Claude Code와 Codex가 남기는 로그에서 읽습니다. 공식 지원 형식이 아니어서 업데이트 뒤 읽지 못할 수 있습니다.

## 개인정보

LoadGlow는 세션 로그를 이 Mac 안에서만 읽고 외부로 보내지 않습니다. 한도와 로그인 상태는 설치된 `claude`와 `codex` 명령으로 확인하며, 이때 두 도구가 각자의 서버와 통신합니다.

## 개발

```sh
swift test
```

코드 구조와 주의할 점은 [AGENTS.md](AGENTS.md)에 있습니다.

Claude와 OpenAI 로고는 [Simple Icons](https://simpleicons.org)(CC0)에서 가져왔으며, 상표권은 각 회사에 있습니다.
