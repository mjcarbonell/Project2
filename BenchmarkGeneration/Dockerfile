# GGMIB: grammar generation, mutation/injection and the clone detectors (NiCad, CloneWorks, Tamer, StoneDetector).
#   docker build -t ggmib .
#   docker run --rm -it -v "$PWD:/work" ggmib                      # Rascal REPL (paste the experiment lines from README)
#   docker run --rm -v "$PWD:/work" ggmib Type1Mutator --genreName Shallow
# TXL and NiCad can't be downloaded by script (txl.ca uses a form): put the FreeTXL Linux 64-bit tarball and
# NiCad-6.2.tar.gz in tools/vendor/ first (see README, "Docker").
FROM ubuntu:26.04

ENV DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8 LC_ALL=C.UTF-8
RUN apt-get update -qq \
 && apt-get install -y -qq build-essential openjdk-25-jdk maven unzip git curl ca-certificates python3 python3-openpyxl \
 && rm -rf /var/lib/apt/lists/*

# Detectors are built in /root; the mutators run them from ~ (e.g. ~/NiCad-6.2)
WORKDIR /root

# --- TXL + NiCad 6.2 --------------------------------------------------------------------------------
# txl.ca has no direct download links: put the FreeTXL Linux 64-bit tarball and NiCad-6.2.tar.gz in tools/vendor/.
COPY tools/vendor/ /tmp/vendor/
RUN set -e; cd /tmp/vendor \
 && tar xzf "$(ls | grep -i txl | head -1)" -C /tmp \
 && d="$(dirname "$(find /tmp -path /tmp/vendor -prune -o -type f -name txl -path '*/bin/*' -print | head -1)")/.." \
 && cp "$d"/bin/* /usr/local/bin/ \
 && mkdir -p /usr/local/lib/txl && cp -r "$d"/lib/* /usr/local/lib/txl/ \
 && txl -V 2>&1 | head -1 \
 && tar xzf NiCad-6.2.tar.gz -C /root \
 && make -C /root/NiCad-6.2 \
 && rm -rf /tmp/vendor
# Our minsize=1 configs (t1small = type1, t2small = type2c); strip CRLF from a Windows checkout
COPY tools/nicad-config/ /root/NiCad-6.2/config/
RUN sed -i 's/\r$//' /root/NiCad-6.2/config/t1small.cfg /root/NiCad-6.2/config/t2small.cfg

# --- CloneWorks (commit 4e9f55b) -------------------------------------------------------------------
RUN git clone -q https://github.com/jeffsvajlenko/CloneWorks.git \
 && cd CloneWorks && git checkout -q 4e9f55b && ./build && make -C txl

# --- Tamer (commit fc54257 + tools/tamer-portable.patch) -------------------------------------------
# Upstream reads a hard-coded Windows folder (D:\...) and splits paths on '\'; the patch reads -Dfiledir and
# splits on '/'. Built with the authors' Maven config (pom.xml: javaparser 3.24.4, shade plugin -> one jar).
COPY tools/tamer-portable.patch /tmp/
RUN sed -i 's/\r$//' /tmp/tamer-portable.patch \
 && git clone -q https://github.com/Tiancheng-htc/Tamer.git \
 && cd Tamer && git checkout -q fc54257 && git apply /tmp/tamer-portable.patch \
 && cd sourcecode && mvn -q -Dmaven.test.skip=true package

# --- StoneDetector (commit de8a5eb, unchanged) ------------------------------------------------------
# Its Gradle 6.3 wrapper needs Java <= 14 to build, so a JDK 11 goes into /root/jdk11 (running works on Java >= 11).
RUN mkdir jdk11 \
 && curl -sSfL https://api.adoptium.net/v3/binary/latest/11/ga/linux/x64/jdk/hotspot/normal/eclipse \
    | tar -xz -C jdk11 --strip-components=1 \
 && git clone -q https://github.com/StoneDetector/StoneDetector.git \
 && cd StoneDetector && git checkout -q de8a5eb && JAVA_HOME=/root/jdk11 ./gradlew -q jar


 # Rascal 0.43.0 (the version in pom.xml)
RUN curl -sSfL -o /opt/rascal.jar \
    https://releases.usethesource.io/maven/org/rascalmpl/rascal/0.43.0/rascal-0.43.0.jar

# The project is mounted at /work
ENV GGMIB_ROOT=/work
WORKDIR /work
ENTRYPOINT ["java", "-Xss64m", "-jar", "/opt/rascal.jar"]