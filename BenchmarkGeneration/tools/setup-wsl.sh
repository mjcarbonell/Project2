#!/usr/bin/env bash
# Installs the clone detectors used by Type1Mutator.rsc and Type2Mutator.rsc into $HOME, at the versions
# the experiments were run with. Run inside WSL (Ubuntu) from the BenchmarkGeneration folder:
#     bash tools/setup-wsl.sh
# Already-installed tools are skipped, so it is safe to run again.
set -euo pipefail

TOOLS="$(cd "$(dirname "$0")" && pwd)"
cd "$HOME"

echo "== system packages (gcc, make, Java, unzip, git)"
SUDO=$([ "$(id -u)" -eq 0 ] && echo "" || echo sudo)   # no sudo as root (Docker)
$SUDO apt-get update -qq
$SUDO apt-get install -y -qq build-essential openjdk-25-jdk unzip git curl

# --- TXL (needed by NiCad and CloneWorks) ---------------------------------------------------------
# FreeTXL is distributed from https://www.txl.ca/ (Downloads page). Download the Linux 64-bit
# release (we used TXL v10.8b), unpack it and run its InstallTxl script, so that `txl` is on the PATH.
if ! command -v txl >/dev/null; then
    echo "!! TXL not found. Install FreeTXL from https://www.txl.ca/ first (see README), then rerun." >&2
    exit 1
fi
echo "== TXL: $(txl -V 2>&1 | head -1)"

# --- NiCad 6.2 ------------------------------------------------------------------------------------
# Download NiCad 6.2 from https://www.txl.ca/ (NiCad page) into $HOME as NiCad-6.2.tar.gz.
if [ ! -x "$HOME/NiCad-6.2/nicad6" ]; then
    [ -f "$HOME/NiCad-6.2.tar.gz" ] || { echo "!! Put NiCad-6.2.tar.gz in $HOME (see README), then rerun." >&2; exit 1; }
    tar xzf NiCad-6.2.tar.gz
    (cd NiCad-6.2 && make)
fi
# Our minsize=1 configurations (every generated method is one line)
cp "$TOOLS"/nicad-config/*.cfg "$HOME/NiCad-6.2/config/"
echo "== NiCad 6.2 ready"

# --- PMD CPD 7.29.0 -------------------------------------------------------------------------------
if [ ! -x "$HOME/pmd/bin/pmd" ]; then
    curl -sSLO https://github.com/pmd/pmd/releases/download/pmd_releases%2F7.29.0/pmd-dist-7.29.0-bin.zip
    unzip -q pmd-dist-7.29.0-bin.zip
    mv pmd-bin-7.29.0 pmd
fi
echo "== $("$HOME/pmd/bin/pmd" --version 2>&1 | grep '^PMD')"

# --- Duplo 2.3.12 ---------------------------------------------------------------------------------
if [ ! -x "$HOME/duplo/duplo" ]; then
    mkdir -p duplo
    curl -sSL -o duplo/duplo-linux.zip https://github.com/dlidstrom/Duplo/releases/download/v2.3.12/duplo-linux.zip
    (cd duplo && unzip -q duplo-linux.zip && chmod +x duplo)
fi
echo "== Duplo ready"

# --- CloneWorks (commit 4e9f55b) ------------------------------------------------------------------
if [ ! -x "$HOME/CloneWorks/cwdetect" ] || [ ! -f "$HOME/CloneWorks/txl/c-extract-files.x" ]; then
    [ -d CloneWorks ] || git clone -q https://github.com/jeffsvajlenko/CloneWorks.git
    (cd CloneWorks && git checkout -q 4e9f55b && ./build && cd txl && make)
fi
echo "== CloneWorks ready"

# --- TinyPDG / Scorpio (commit 8f31cb6 + our method-coverage patch) -------------------------------
if [ ! -x "$HOME/TinyPDG/build/install/TinyPDG/bin/scorpio" ]; then
    [ -d TinyPDG ] || git clone -q https://github.com/YoshikiHigo/TinyPDG.git
    (cd TinyPDG && git checkout -q 8f31cb6 \
        && (git apply --check "$TOOLS/scorpio-method-coverage.patch" 2>/dev/null \
            && git apply "$TOOLS/scorpio-method-coverage.patch" || echo "   patch already applied") \
        && ./gradlew -q installDist)
fi
echo "== Scorpio ready (patched)"

# --- Tamer (commit fc54257 + our portability patch) ------------------------------------------------
# Upstream reads a hard-coded Windows folder and prints results; the patch takes -Dfiledir, -Doutputpath and
# -Dtamer.threshold and writes "id1,id2" pairs. Compiled with javac against javaparser 3.24.4 (no Maven needed).
if [ ! -f "$HOME/Tamer/sourcecode/build/org/example/main.class" ]; then
    [ -d Tamer ] || git clone -q https://github.com/Tiancheng-htc/Tamer.git
    (cd Tamer && git checkout -q fc54257 \
        && (git apply --check "$TOOLS/tamer-portable.patch" 2>/dev/null \
            && git apply "$TOOLS/tamer-portable.patch" || echo "   patch already applied") \
        && cd sourcecode && mkdir -p lib build \
        && curl -sSfL -o lib/javaparser-core-3.24.4.jar \
            https://repo1.maven.org/maven2/com/github/javaparser/javaparser-core/3.24.4/javaparser-core-3.24.4.jar \
        && javac -nowarn -d build -cp lib/javaparser-core-3.24.4.jar src/main/java/org/example/*.java)
fi
echo "== Tamer ready (patched)"

# --- StoneDetector (commit de8a5eb, unchanged) ------------------------------------------------------
# Its Gradle 6.3 wrapper needs Java <= 14 to build, so a portable JDK 11 goes into ~/jdk11 (running works on any Java >= 11).
if [ ! -f "$HOME/StoneDetector/build/libs/StoneDetector.jar" ]; then
    if [ ! -x "$HOME/jdk11/bin/java" ]; then
        curl -sSfL -o jdk11.tar.gz https://api.adoptium.net/v3/binary/latest/11/ga/linux/x64/jdk/hotspot/normal/eclipse
        mkdir -p jdk11 && tar -xzf jdk11.tar.gz -C jdk11 --strip-components=1 && rm jdk11.tar.gz
    fi
    [ -d StoneDetector ] || git clone -q https://github.com/StoneDetector/StoneDetector.git
    (cd StoneDetector && git checkout -q de8a5eb && JAVA_HOME="$HOME/jdk11" ./gradlew -q jar)
fi
echo "== StoneDetector ready"

echo
echo "All detectors installed. Next: set wslRoot in src/main/rascal/Evaluate.rsc (see README)."
