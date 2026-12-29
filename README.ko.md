<p align="center">
  <img src="docs/icon.png" width="128" alt="LoadGlow 앱 아이콘">
</p>

<h1 align="center">LoadGlow</h1>

<p align="center"><a href="README.md">English</a> | 한국어 | <a href="README.ja.md">日本語</a></p>

CPU, 메모리, AI 사용량을 한눈에 보여주는 macOS 메뉴바 앱입니다. 많이 쓸수록 메뉴바 아이콘에 색이 많이 찹니다.

**[macOS용 다운로드](https://github.com/wngus457/LoadGlow/releases/latest/download/LoadGlow.dmg)** (Apple Silicon, Intel 모두 지원)

> Anthropic, OpenAI와 관계없는 비공식 앱입니다. 두 회사가 만들거나 보증하지 않습니다.

## 화면

### 메뉴바

<img src="docs/menubar-tokens.png" width="720" alt="메뉴바 아이콘 예시. 왼쪽부터 한가할 때, 보통, 바쁠 때이고 바쁠수록 아이콘에 색이 많이 찬다">

왼쪽부터 한가할 때, 보통, 바쁠 때입니다. 위는 어두운 메뉴바, 아래는 밝은 메뉴바입니다.

- **CPU(분홍)와 메모리(파랑):** 사용률이 높을수록 색이 가운데서 넓게 번집니다. 2초마다 갱신합니다.
- **Claude(주황색 토큰 더미)와 Codex(흰색 또는 검은색 토큰 더미):** 최근 1분 동안 토큰을 많이 쓸수록 더미가 아래부터 켜집니다. 옆의 숫자는 한도 사용률이고, AI마다 5시간 한도와 주간 한도 중 고른 쪽을 표시합니다. 더미와 숫자의 기준이 달라서, 그림처럼 숫자가 같아도 켜진 개수는 다를 수 있습니다.
- 표시할 항목은 팝오버 맨 아래에서 고릅니다. 모두 끄면 칩 아이콘만 남습니다. 연결하지 않은 AI는 표시하지 않습니다.

### 메뉴바를 클릭하면

| 어두운 모드 | 밝은 모드 |
|---|---|
| <img src="docs/panel-dark-ko.png" width="330" alt="어두운 모드 팝오버. CPU와 메모리를 많이 쓰는 앱 5개씩, Claude와 Codex의 계정과 세션별 토큰을 보여준다"> | <img src="docs/panel-light-ko.png" width="330" alt="밝은 모드 팝오버. 내용은 어두운 모드와 같다"> |

위에서부터 다음 순서입니다.

1. **CPU를 많이 쓰는 앱, 메모리를 많이 쓰는 앱:** 5개씩 보여주고 바로 종료할 수 있습니다. 5초 안에 종료되지 않으면 강제 종료 버튼이 나옵니다.
2. **Claude와 Codex:** 연결된 계정과 5시간·주간 한도 사용률입니다. `5시간`이나 `주간`을 누르면 그 AI의 메뉴바 값이 바뀝니다. 5시간 한도가 없는 계정에는 버튼 없이 주간 값만 나옵니다. `로그인 명령 복사`를 누르고 터미널에 붙여 넣어 로그인하면 1분 안에 그 계정이 연결됩니다. 다른 계정으로 바꾸려면 연결을 해제한 뒤 다시 연결합니다.
3. **AI 세션:** 최근 5분 안에 쓴 세션의 최근 1분 토큰과 누적 토큰입니다. 토큰을 빠르게 쓰는 세션일수록 색이 길게 번집니다.
4. **앱 설정:** 메뉴바에 표시할 항목을 켜고 끕니다. 색이 칠해진 항목이 메뉴바에 나옵니다. Mac에 로그인할 때 자동으로 실행되게 하거나, 업데이트를 확인하거나, LoadGlow를 종료합니다.

스크린샷의 앱 사용량, 계정, 세션은 예시 데이터입니다.

### 언어

한국어, 영어, 일본어를 지원합니다. Mac의 첫 번째 언어가 한국어나 일본어면 그 언어로, 그 밖에는 영어로 표시합니다. 언어를 바꾼 뒤에는 LoadGlow를 다시 여세요.

## 필요한 것

- macOS 13 이상 (macOS 15.1, Apple Silicon에서 확인)
- 직접 빌드할 때: Xcode 15 이상 (16.2에서 확인)
- AI 사용량(선택): [Claude Code](https://code.claude.com/docs) 또는 [Codex CLI](https://github.com/openai/codex)

## 설치

[LoadGlow.dmg를 내려받아](https://github.com/wngus457/LoadGlow/releases/latest/download/LoadGlow.dmg) 열고, LoadGlow를 Applications 폴더로 끌어다 놓으세요. 그다음 응용 프로그램 폴더에서 실행하세요. Apple Silicon과 Intel Mac에서 모두 쓸 수 있고, Apple의 공증을 받은 앱입니다.

LoadGlow는 하루에 한 번 새 버전을 확인합니다. 새 버전이 있으면 팝오버 맨 아래에 업데이트 버튼이 나옵니다. 1.0.0에는 이 기능이 없으므로 최신 버전으로 한 번 직접 바꿔 주세요.

### Homebrew

```sh
brew tap wngus457/loadglow https://github.com/wngus457/LoadGlow
brew install --cask wngus457/loadglow/loadglow
```

### 직접 빌드하기

```sh
git clone https://github.com/wngus457/LoadGlow.git
cd LoadGlow
./build-app.sh
open build/LoadGlow.app
```

계속 쓰려면 `build/LoadGlow.app`을 응용 프로그램 폴더로 옮긴 뒤 실행하세요. 직접 빌드한 앱은 빌드한 Mac에서 쓰는 용도로만 서명되므로, 다른 Mac에 복사하면 macOS가 실행을 막을 수 있습니다.

## 숫자 읽는 법

| 표시 | 뜻 |
|---|---|
| 메뉴바 CPU | 전체 코어 기준 사용률 (0~100%) |
| 앱 목록의 CPU | 코어 하나가 100%. 활성 상태 보기와 같으며 100%를 넘을 수 있음 |
| 메뉴바 Claude, Codex | 고른 한도의 사용률. 처음에는 주간 한도 |
| 5시간 | 5시간 한도. 이 한도가 없는 계정은 주간 한도를 표시 |
| 주간 | 주간 한도. Claude는 모든 모델을 합친 값. Codex 무료 요금제는 30일 한도를 대신 표시 |
| 최근 1분 | 그 세션이 최근 1분 동안 쓴 토큰 |
| 누적 | 그 세션이 시작된 뒤 쓴 토큰 |

토큰은 입력, 출력, 캐시 쓰기를 더한 값입니다. 캐시 읽기는 빼므로 다른 도구의 숫자보다 작을 수 있습니다.

## 알아둘 점

- LoadGlow는 터미널과 별개인 앱 전용 로그인을 씁니다. **연결하거나 해제해도 터미널의 Claude Code와 Codex 로그인은 바뀌지 않습니다.** 로그인은 `claude`와 `codex`가 처리하고 앱 전용 폴더(`~/Library/Application Support/LoadGlow`)나 키체인에 저장합니다.
- 세션별 토큰과 아이콘 색은 연결한 계정과 관계없이 이 Mac의 모든 세션을 합쳐 보여줍니다.
- 토큰은 AI의 응답이 기록될 때 늘어납니다. 긴 답변을 만드는 동안에는 바로 바뀌지 않습니다.
- 새로 시작한 세션은 최대 30초 뒤에 나타납니다.
- 토큰은 Claude Code와 Codex가 남기는 로그에서 읽습니다. 공식 지원 형식이 아니어서 업데이트 뒤 읽지 못할 수 있습니다.

## 개인정보

LoadGlow는 세션 로그를 이 Mac 안에서만 읽고 외부로 보내지 않습니다. 한도와 로그인 상태는 설치된 `claude`와 `codex` 명령으로 확인하며, 이때 두 도구가 각자의 서버와 통신합니다. 새 버전을 확인하려고 하루에 한 번 GitHub에 접속합니다.

## 개발

```sh
swift test
```

## 라이선스

[MIT](LICENSE). 업데이트에는 [Sparkle](https://sparkle-project.org)을 쓰며, Sparkle에는 별도의 [라이선스](https://github.com/sparkle-project/Sparkle/blob/2.x/LICENSE)가 적용됩니다.

Claude와 Codex는 각각 Anthropic과 OpenAI의 상표이며, 이 앱에서는 무엇의 사용량인지 알리는 데만 씁니다. 토큰 더미 아이콘은 이 앱을 위해 직접 그린 것이며 두 회사의 로고가 아닙니다.
