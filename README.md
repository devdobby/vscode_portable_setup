# vscode_portable_setup 사용법

<div style="page-break-after: always;"></div>

### 1. 이게 뭐냐면요

* vscode portable version 을 쉽게 준비할 수 있는 스크립트 사용법 문서입니다.

### 2. 이거 만든 이유

1. 우리가 폐쇄망 프로젝트 다닐 때 마다 하는 짓들이 있습니다. 저는 vscode 신봉자로서 ...
   1. vscode 를 다운받고
   2. extensions 를 설치해서
   3. 프로젝트 내 반입해서 remote-ssh 를 하려고 뙇! 보니 접속이 안 되네?
   4. 그러면 commitID 를 확인하고
   5. 또 외부에서 vscode-server 를 다운로드 받아서 반입하고
   6. 이걸 또 반입해서 셋팅해야 합니다...!
2. 개인으로만 따지면 프로젝트 이거 뭐 1년에 몇 번 가겠냐만은, 그래도 이거 만드는게 여간 귀찮은 게 아니라고 말하지 아니지 아니할 수도 없고 ...
3. 그래서 만들었습니다. 누가 쓸 지는 모르겠지만은 무튼 도움이 되면 좋겠네요.

<div style="page-break-after: always;"></div>

### 3. 전제조건

* 외부망 : 인터넷이 되어야 합니다.
  * vscode 다운로드
  * vscode extensions 설치
  * vscode server 다운로드
* 내부망(폐쇄망) : OS Windows
  * OpenSSH(sshd) Client : 보안정책상 막아두는 데가 있습니다. 이게 없으면 아예 안 됩니다. PuTty 로 열심히 하시죠... 화이팅?

### 4. 사용법 설명

1. vscode_portable_setup.zip 을 받아서 풀었다면, 다음과 같은 파일들이 있을겁니다.

   ```powershell
   C:\Users\{UserName}\Documents>tree ./vscode_portable_setup /f /a
   Folder PATH listing for volume Windows
   Volume serial number is 3E63-15ED
   C:\USERS\{UserName}\DOCUMENTS\VSCODE_PORTABLE_SETUP
       extensions_list.txt
       install.bat
       normal.ps1
       README.md
       safe.ps1
       ui.ps1
       ui.ps1.bak

   No subfolders exist
   ```
2. 단순 실행 : install.bat 파일 더블클릭 하세요. 상위 디렉토리에 알아서 셋팅됩니다.
3. 오래 걸리는 작업

   1. vscode 를 다운받을 때(약 180MB)
   2. 압축파일(zip) 생성시
4. extensions_list.txt 파일을 수정하면, vscode extensions 원하는대로 받을 수 있습니다.
5. 에러가 난다면(어지간한 예외처리는 해놨는데(Thanks to G.T. Park))

   1. safe.ps1 를 실행해보세요
   2. 그래도 에러가 난다면(특히 PSSecurityException)

      ```powershell
      powershell -ExecutionPolicy Bypass -File .\safe.ps1
      ```

      로 실행해보세요. 코드는 어지간하면 돌아갑니다. powershell 5.1 까지는 테스트 했습니다.
6. 파일을 수정하겠다면, 인코딩은 UTF-8 with BOM 으로 저장해주세요.

<div style="page-break-after: always;"></div>

### (번외) remote-ssh 를 사용하려면

위를 진행했으면, vscode_portable_{DATE}/server_bin 디렉토리가 생성됐을겁니다.

그 안에는 vscode-server-linux-x64.tar.gz 파일이 있을거고, 약 70~80MB 좀 넘을겁니다

인터넷이 되는 환경이면 걍 진행하면 되는데, 폐쇄망은 그게 아니라서 작업 중에 미리 다운받아놓은겁니다. 이것도 같이 반입을 하셔야 합니다.

remote-ssh 로 일단 서버에 접속을 해보면, 당연히 안 됩니다. "More Actions" 를 통해서 자세한 정보를 볼 수 있습니다.

repository 를 찾다가 폐쇄망이니까 안 되서 뻗는건데, 그 뒤에 서버로 들어가보면

홈 디렉토리에 .vscode-server 디렉토리가 생겼을 겁니다. 서버에 추가로 셋팅을 해줘야 합니다.

\* 일단 최신(2025.12.16) 기준, 그 전부터이긴 했지만,, 이전과 디렉토리 구조가 달라졌습니다.

~~예전에는 ~/.vscode-server/bin/[CommitId]~~ 였습니다만은, 현재는 아래와 같습니다.

```bash
[forllm@gpu:/home/forllm] $ tree -d -L 2 ./.vscode-server/
./.vscode-server/
├── cli
│   └── servers
├── data
│   ├── CachedExtensionVSIXs
│   ├── CachedProfilesData
│   ├── Machine
│   ├── User
│   └── logs
└── extensions
    ├── github.copilot-1.388.0
    ├── github.copilot-chat-0.33.5
    └── github.copilot-chat-0.35.0
```

```bash
[forllm@gpu:/home/forllm] $ tree -d -L 3 ./.vscode-server/cli/servers/
./.vscode-server/cli/servers/
├── Stable-1e3c50d64110be466c0b4a45222e81d2c9352888
│   └── server
│       ├── bin
│       ├── extensions
│       ├── node_modules
│       └── out
├── Stable-7d842fb85a0275a4a8e4d7e040d2625abbf7f084
│   └── server
│       ├── bin
│       ├── extensions
│       ├── node_modules
│       └── out
├── ...
```

Stable- 뒤의 문자열이 CommitId 입니다. 참고로 CommitId 는, vscode_portable_{DATE}/resources/app/product.json 안에 있습니다.

그럼 설정을 어떻게 해줘야 하는가?

* ~/.vscode-server/cli/servers/Stable-{CommitId}/server 디렉토리를 생성합니다.

  ```bash
  mkdir -p ~/.vscode-server/cli/servers/Stable-{CommitId}/server
  ```
* vscode-server-linux-x64.tar.gz 를 위의 server 위치까지 옮깁니다.
* 그리고 그걸 1depth 로 풉니다.

  ```bash
  tar -zxf vscode-server-linux-x64.tar.gz --strip-components 1
  ```
* 그리고 다시 클라이언트 vscode 에서 서버로 remote-ssh 접속합니다. 그럼 돼야합니다. 만약에 안 되면 그 때부터는 로그를 확인하고 ... 화이팅
