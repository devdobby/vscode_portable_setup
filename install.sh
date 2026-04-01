#!/bin/bash
# ==========================================
# VS Code Portable (Parent Dir Install Ver)
# ==========================================

# Exit immediately if a command exits with a non-zero status.
set -euo pipefail

# Set locale for UTF-8 output
export LC_ALL=en_US.UTF-8
export LANG=en_US.UTF-8

# --- [Dependency Check] ---
check_dependency() {
    if ! command -v "$1" &> /dev/null; then
        echo -e "\e[31m오류: '$1' 명령어를 찾을 수 없습니다. 설치해주세요.\e[0m" >&2
        exit 1
    fi
}

check_dependency "bc"
check_dependency "unzip"
check_dependency "jq"
check_dependency "zip"
# Check for either wget or curl
if ! command -v wget &> /dev/null && ! command -v curl &> /dev/null; then
    echo -e "\e[31m오류: 'wget' 또는 'curl' 명령어를 찾을 수 없습니다. 둘 중 하나를 설치해주세요.\e[0m" >&2
    exit 1
fi

# --- [1. 사용자 설정] ---
# 설치될 폴더 이름 (날짜 자동 생성)
DATE_STRING=$(date +%Y%m%d)
TARGET_FOLDER_NAME="vscode_portable_$DATE_STRING"

# --- [2. 기본 설정] ---
# ProgressPreference is PowerShell specific, no direct shell equivalent needed for 'SilentlyContinue'
# Console OutputEncoding is handled by LC_ALL/LANG exports

# ------------------------------------------
# [경로 설정 로직]
# ------------------------------------------
# 1) 입력(Input): 스크립트와 설정 파일이 있는 곳
SCRIPT_DIR=$(dirname "$(readlink -f "$0")")

# 2) 출력(Output): 설치가 진행될 곳 (스크립트의 상위 폴더)
#    예) /home/user/dev/vscode_portable_setup -> /home/user/dev
INSTALL_BASE_DIR=$(dirname "$SCRIPT_DIR")

# 3) 최종 경로 조립
INSTALL_DIR="${INSTALL_BASE_DIR}/${TARGET_FOLDER_NAME}"
echo "install directory: $INSTALL_DIR"
RESULT_ZIP_PATH="${INSTALL_BASE_DIR}/${TARGET_FOLDER_NAME}.zip"
RESULT_ZIP_PATH="${SCRIPT_DIR}/${TARGET_FOLDER_NAME}.zip"
DOWNLOAD_CACHE_PATH="${SCRIPT_DIR}/vscode_setup_cache.zip"

# 설정 파일은 스크립트 옆에 있는 것을 읽음
LIST_FILE_PATH="${SCRIPT_DIR}/extensions_list.txt"

# VS Code 클라이언트 다운로드 URL (Windows-x64 버전으로 변경)
VSCODE_URL="https://update.code.visualstudio.com/latest/win32-x64-archive/stable"

# ------------------------------------------
# [UI 함수들]
# ------------------------------------------

# Function to get file size in bytes (portable for Linux/macOS)
get_file_size() {
    local file="$1"
    if [ -f "$file" ]; then
        if stat --version 2>/dev/null | grep -q "GNU"; then
            # 1. GNU stat (Linux / Rocky Linux)
            stat -c %s "$file"
        elif stat -f %z "$file" >/dev/null 2>&1; then
            # 2. BSD stat (macOS)
            stat -f %z "$file"
        else
            # 3. Fallback: du (macOS에서는 -k로 읽고 계산하거나 ls 활용)
            # macOS du에는 -b가 없으므로 ls를 사용하는 것이 가장 정확함
            ls -nl "$file" | awk '{print $5}'
        fi
    else
        echo 0
    fi
}

# Watch-Download equivalent
watch_download() {
    local job_pid="$1"
    local dest_path="$2"
    local total_size="$3"
    local symbol_full="█"
    local symbol_empty="░"
    local bar_width=30

    while kill -0 "$job_pid" 2>/dev/null; do
        current_size=$(get_file_size "$dest_path")
        percent=0
        if [ "$total_size" -gt 0 ]; then
            percent=$(echo "scale=0; ($current_size * 100) / $total_size" | bc)
            percent=$(($percent > 100 ? 100 : $percent)) # Cap at 100%
        fi

        filled=$(( (percent * bar_width) / 100 ))
        bar=""
        for ((i=0; i<bar_width; i++)); do
            if ((i < filled)); then
                bar+="$symbol_full"
            else
                bar+="$symbol_empty"
            fi
        done

        cur_mb=$(echo "scale=1; $current_size / (1024*1024)" | bc)
        tot_mb=$(echo "scale=1; $total_size / (1024*1024)" | bc)

        printf "\r  [%s] %s%% (%s / %s MB) " "$bar" "$percent" "$cur_mb" "$tot_mb"
        sleep 0.2
    done
    wait "$job_pid" # Ensure the background job completes and capture its exit status
    echo "" # Newline after progress bar
}

# Watch-Zip equivalent (simplified, as zip doesn't give real-time progress easily)
watch_zip() {
    local job_pid="$1"
    local zip_path="$2"
    local source_size="$3"
    local symbol_full="▒"
    local symbol_empty="░"
    local bar_width=30

    while kill -0 "$job_pid" 2>/dev/null; do
        current_size=$(get_file_size "$zip_path")
        percent=0
        if [ "$source_size" -gt 0 ]; then
            percent=$(echo "scale=0; ($current_size * 100) / $source_size" | bc)
            percent=$(($percent > 100 ? 100 : $percent)) # Cap at 100%
        fi
        
        display_percent=$(($percent > 100 ? 100 : $percent))
        filled=$(( (display_percent * bar_width) / 100 ))
        bar=""
        for ((i=0; i<bar_width; i++)); do
            if ((i < filled)); then
                bar+="$symbol_full"
            else
                bar+="$symbol_empty"
            fi
        done

        cur_mb=$(echo "scale=1; $current_size / (1024*1024)" | bc)
        printf "\r  [%s] %s%% (압축중: %s MB) " "$bar" "$percent" "$cur_mb"
        sleep 0.2
    done
    wait "$job_pid"
    local full_bar=""
    for ((i=0; i<bar_width; i++)); do full_bar+="$symbol_full"; done
    echo -e "\r  [\e[32m${full_bar}\e[0m] 100% (압축 완료!)             " # Green color
}


# Watch-Spinner equivalent
watch_spinner() {
    local job_pid="$1"
    local message="$2"
    local frames=("-", "\\", "|", "/")
    local i=0
    local num_frames=${#frames[@]}

    while kill -0 "$job_pid" 2>/dev/null; do
        printf "\r  %s... %s " "$message" "${frames[$i]}"
        sleep 0.1
        i=$(( (i + 1) % num_frames ))
    done
    wait "$job_pid"
    printf "\r  %s... 완료!    \n" "$message"
}

clear
echo "=========================================="
echo "   VS Code Portable (상위 폴더 설치)"
echo "=========================================="
echo -e " [\e[30m설정 위치\e[0m] ${SCRIPT_DIR}" # DarkGray
echo -e " [\e[37m설치 위치\e[0m] ${INSTALL_DIR}" # White

# 1. 설정 파일 확인
echo -e "\n[\e[36m1/6\e[0m] 설정 파일 확인 (extensions_list.txt)" # Cyan
if [ ! -f "$LIST_FILE_PATH" ]; then
    DEFAULT_CONTENT="# [VS Code 확장 프로그램 목록]\nMS-CEINTL.vscode-language-pack-ko\nesbenp.prettier-vscode\nms-python.python"
    echo -e "$DEFAULT_CONTENT" > "$LIST_FILE_PATH"
    echo -e "  -> \e[33m기본 목록 파일 생성됨.\e[0m" # Yellow
fi

EXTENSIONS=()
while IFS= read -r line; do
    trimmed_line=$(echo "$line" | xargs) # Trim whitespace
    if [[ -n "$trimmed_line" && ! "$trimmed_line" =~ ^# ]]; then
        EXTENSIONS+=("$trimmed_line")
    fi
done < "$LIST_FILE_PATH"
echo "  -> 설치할 확장: ${#EXTENSIONS[@]}개"

# 2. 클라이언트 다운로드
echo -e "\n[\e[36m2/6\e[0m] 클라이언트 다운로드" # Cyan
NEED_DOWNLOAD=true
if [ -f "$DOWNLOAD_CACHE_PATH" ]; then
    CACHED_SIZE=$(get_file_size "$DOWNLOAD_CACHE_PATH")
    # Check if cached file is reasonably large (e.g., > 50MB)
    if [ "$CACHED_SIZE" -gt 50000000 ]; then
        CACHED_MB=$(echo "scale=1; $CACHED_SIZE / (1024*1024)" | bc)
        echo -e "  -> [\e[32m캐시 사용\e[0m] 파일 있음 (${CACHED_MB} MB)" # Green
        NEED_DOWNLOAD=false
    fi
fi

TOTAL_SIZE=0
if "$NEED_DOWNLOAD"; then
    echo "  -> 다운로드 중..."
    # Get Content-Length using curl HEAD request
    TOTAL_SIZE=$(curl -sI "$VSCODE_URL" | grep -i 'Content-Length:' | awk '{print $2}' | tr -d '\r')
    if [ -z "$TOTAL_SIZE" ]; then
        echo -e "  -> \e[33mContent-Length를 가져올 수 없습니다. 기본값 사용 (120MB).\e[0m" # Yellow
        TOTAL_SIZE=120000000 # Default if Content-Length not found
    fi

    # Download in background and watch progress
    # Using wget for better progress indication if available, otherwise curl
    if command -v wget &> /dev/null; then
        wget -O "$DOWNLOAD_CACHE_PATH" "$VSCODE_URL" &
    else
        curl -L -o "$DOWNLOAD_CACHE_PATH" "$VSCODE_URL" &
    fi
    DOWNLOAD_PID=$!
    watch_download "$DOWNLOAD_PID" "$DOWNLOAD_CACHE_PATH" "$TOTAL_SIZE"
fi

# 3. 압축 해제
echo -e "\n[\e[36m3/6\e[0m] 압축 해제 및 설정" # Cyan
mkdir -p "$INSTALL_DIR"

# Unzip in background and watch with spinner
unzip -o -q "$DOWNLOAD_CACHE_PATH" -d "$INSTALL_DIR" &
UNZIP_PID=$!
watch_spinner "$UNZIP_PID" "  -> 파일 압축 푸는 중"

mkdir -p "$INSTALL_DIR/data"
mkdir -p "$INSTALL_DIR/data/tmp"

# 4. 확장 설치
echo -e "\n[\e[36m4/6\e[0m] 확장 프로그램 설치" # Cyan
# CODE_BIN="${INSTALL_DIR}/code.cmd" # Windows executable
CODE_BIN="${INSTALL_DIR}/Code.exe"
VSIX_CACHE_DIR="${INSTALL_DIR}/data/extensions_vsix_cache"
mkdir -p "$VSIX_CACHE_DIR"

# Note: This script assumes that 'code.cmd' (a Windows executable) can be executed
# in the current environment (e.g., via Wine or WSL).
# If running on a pure Linux environment without such compatibility,
# the extension installation steps will fail.
# The extensions listed in 'extensions_list.txt' are for the VS Code client.

if [ "${#EXTENSIONS[@]}" -gt 0 ] && [ -f "$CODE_BIN" ]; then
    echo "  -> 확장 프로그램 VSIX 파일 캐싱 및 설치 시작..."
    for EXT in "${EXTENSIONS[@]}"; do
        echo "  -> 처리 중: $EXT"

: << 'END'
        # 리눅스 혹은 맥OS 환경에서는 Code.exe 를 실행할 수가 없음
        # 1. Download VSIX to cache directory as requested
        # The --download-extension command downloads the VSIX to the specified directory.
        ( "$CODE_BIN" --download-extension "$EXT" --out "$VSIX_CACHE_DIR" &>/dev/null ) &
        DOWNLOAD_VSIX_PID=$!
        watch_spinner "$DOWNLOAD_VSIX_PID" "  -> VSIX 다운로드 중: $EXT"

        # 2. Install the extension
        # VS Code's --install-extension command will handle using cached VSIX or downloading if needed.
        ( "$CODE_BIN" --install-extension "$EXT" --force &>/dev/null ) &
        EXT_INSTALL_PID=$!
        watch_spinner "$EXT_INSTALL_PID" "  -> 설치 중: $EXT"

END

        # 대신, 다운로드 진행
        # 점(.)을 기준으로 Publisher와 Name 분리
        PUBLISHER=$(echo $EXT | cut -d. -f1)
        EXT_NAME=$(echo $EXT | cut -d. -f2)

        # 다운로드 주소 조합
        DOWNLOAD_URL="https://marketplace.visualstudio.com/_apis/public/gallery/publisher/${PUBLISHER}/extension/${EXT_NAME}/latest/assetbyname/Microsoft.VisualStudio.Services.VSIXPackage"
        echo "  -> 다운로드 URL: $DOWNLOAD_URL"
        # 다운로드 실행 (-L 옵션은 리다이렉트 허용을 위해 필수입니다)
        curl -L "$DOWNLOAD_URL" -o "${VSIX_CACHE_DIR}/${EXT}.vsix"

    done
fi

# 5. 서버 파일 다운로드
echo -e "\n[\e[36m5/6\e[0m] VS Code 서버 파일 준비 (Remote용)" # Cyan

# PRODUCT_JSON_PATH="${INSTALL_DIR}/resources/app/product.json"
PRODUCT_JSON_PATH=`find "${INSTALL_DIR}" -name "product.json" -type f`
if [ -f "$PRODUCT_JSON_PATH" ]; then
    COMMIT_ID=$(jq -r '.commit' "$PRODUCT_JSON_PATH")
    echo -e "  -> \e[33m버전 감지\e[0m: ${COMMIT_ID}" # Yellow

    SERVER_BIN_DIR="${INSTALL_DIR}/server_bin"
    mkdir -p "$SERVER_BIN_DIR"
    # Note: The 'server_bin' directory in the portable client is for storing the VS Code server binary
    # (vscode-server-linux-x64.tar.gz) which the client will upload to a remote Linux host.
    # Extensions for the remote server are installed *on the remote host* by the server itself,
    # not pre-packaged into this client-side 'server_bin' directory.

    SERVER_TAR_PATH="${SERVER_BIN_DIR}/vscode-server-linux-x64.tar.gz"
    SERVER_URL="https://update.code.visualstudio.com/commit:${COMMIT_ID}/server-linux-x64/stable"

    if [ -f "$SERVER_TAR_PATH" ] && [ -s "$SERVER_TAR_PATH" ]; then
        echo "서버 파일이 정상적으로 준비되어 있습니다."
    else
        SRV_TOTAL_SIZE=0
        echo "  -> 서버 파일 다운로드 중..."
        SRV_TOTAL_SIZE=$(curl -sI "$SERVER_URL" | grep -i 'Content-Length:' | awk '{print $2}' | tr -d '\r')
        if [ -z "$SRV_TOTAL_SIZE" ]; then
            echo -e "  -> \e[33mContent-Length를 가져올 수 없습니다. 기본값 사용 (50MB).\e[0m" # Yellow
            SRV_TOTAL_SIZE=50000000 # Default if Content-Length not found
        fi

        if command -v wget &> /dev/null; then
            wget -O "$SERVER_TAR_PATH" "$SERVER_URL" &
        else
            curl -L -o "$SERVER_TAR_PATH" "$SERVER_URL" &
        fi
        SERVER_DOWNLOAD_PID=$!
        watch_download "$SERVER_DOWNLOAD_PID" "$SERVER_TAR_PATH" "$SRV_TOTAL_SIZE"
    fi
else
    echo -e "  -> [\e[31m오류\e[0m] product.json 없음." # Red
fi


# 폴더 전체 용량(바이트) 추출 함수
get_dir_size() {
    local target_dir="$1"
    if [[ "$OSTYPE" == "darwin"* ]]; then
        # 1. macOS (BSD): -sk로 KB를 구한 뒤 바이트로 변환 (* 1024)
        # 또는 'find'와 'stat' 조합이 가장 정확함
        find "$target_dir" -type f -ls | awk '{sum += $7} END {print sum}'
    else
        # 2. Linux (GNU): du -sb 사용
        du -sb "$target_dir" | awk '{print $1}'
    fi
}

# 6. 백업
echo -e "\n[\e[36m6/6\e[0m] 마무리" # Cyan
read -p "  >> '${TARGET_FOLDER_NAME}' 폴더를 압축하시겠습니까? (y/n) " ZIP_CHOICE
if [ "$ZIP_CHOICE" == 'y' ]; then
    if [ -f "$RESULT_ZIP_PATH" ]; then
        rm -f "$RESULT_ZIP_PATH"
    fi
    echo -n "  -> 용량 계산 중..."
    # du -sb gives size in bytes, -s for summary, -b for bytes
    # SOURCE_SIZE=$(du -sb "$INSTALL_DIR" | awk '{print $1}')
    SOURCE_SIZE=$(get_dir_size "$INSTALL_DIR")
    echo -e " \e[30m완료!\e[0m" # Gray

    # Zip in background and watch with custom progress
    # Change directory to INSTALL_DIR to zip its contents directly, not the folder itself
    (cd "$INSTALL_DIR" && zip -r "$RESULT_ZIP_PATH" .) &
    ZIP_PID=$!
    watch_zip "$ZIP_PID" "$RESULT_ZIP_PATH" "$SOURCE_SIZE"
    echo -e "  -> 저장 위치: \e[37m${RESULT_ZIP_PATH}\e[0m" # White
fi

echo -e "\n=========================================="
echo -e " \e[36m작업 완료! (엔터: 종료)\e[0m" # Cyan
echo "=========================================="
read -p ""