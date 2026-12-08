# GGMIB: grammar generation, mutation/injection and the clone detectors (NiCad, CloneWorks, Tamer, StoneDetector).
#   docker build -t ggmib .
#   docker run --rm -it -v "$PWD:/work" ggmib                      # Rascal REPL (paste the experiment lines from README)
#   docker run --rm -v "$PWD:/work" ggmib Type1Mutator --genreName Shallow
# TXL and NiCad can't be downloaded by script (txl.ca uses a form): put the FreeTXL Linux 64-bit tarball and
# NiCad-6.2.tar.gz in tools/vendor/ first (see README, "Docker").
FROM ubuntu:26.04

ENV DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8 LC_ALL=C.UTF-8
RUN apt-get update -qq \
 && apt-get install -y -qq build-essential openjdk-25-jdk unzip git curl ca-certificates python3 python3-openpyxl \
 && rm -rf /var/lib/apt/lists/*

# TXL: the FreeTXL tarball holds bin/ and lib/; install them where InstallTxl would (/usr/local)
COPY tools/vendor/ /tmp/vendor/
RUN set -e; cd /tmp/vendor \
 && tar xzf "$(ls | grep -i txl | head -1)" -C /tmp \
 && d="$(dirname "$(find /tmp -path /tmp/vendor -prune -o -type f -name txl -path '*/bin/*' -print | head -1)")/.." \
 && cp "$d"/bin/* /usr/local/bin/ \
 && mkdir -p /usr/local/lib/txl && cp -r "$d"/lib/* /usr/local/lib/txl/ \
 && txl -V 2>&1 | head -1 \
 && cp /tmp/vendor/NiCad-6.2.tar.gz /root/

# The detectors, at the pinned versions and with our patches (same script as for WSL)
COPY tools/ /opt/ggmib-tools/
# a Windows checkout has CRLF line endings, which break bash and git apply
RUN find /opt/ggmib-tools -type f \( -name '*.sh' -o -name '*.patch' -o -name '*.cfg' \) -exec sed -i 's/\r$//' {} +
RUN bash /opt/ggmib-tools/setup-wsl.sh && rm -rf /root/*.tar.gz /root/*.zip /tmp/vendor

# Rascal 0.43.0 (the version in pom.xml)
RUN curl -sSfL -o /opt/rascal.jar \
    https://releases.usethesource.io/maven/org/rascalmpl/rascal/0.43.0/rascal-0.43.0.jar

# The project is mounted at /work; Evaluate.rsc builds the detector paths from GGMIB_ROOT
ENV GGMIB_ROOT=/work
WORKDIR /work
ENTRYPOINT ["java", "-Xss64m", "-jar", "/opt/rascal.jar"]
