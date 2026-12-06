# syntax=docker/dockerfile:1
ARG UID=1000
ARG VERSION=EDGE
ARG RELEASE=0
ARG BASE_IMAGE=registry.fedoraproject.org/fedora-toolbox:45

########################################
# Base stage
########################################
FROM ${BASE_IMAGE} AS base

# Set dnf config
RUN cat <<-"EOF" > /etc/dnf/dnf.conf
[main]
install_weak_deps=False
tsflags=nodocs
EOF

########################################
# Font unpack stage
########################################
FROM base AS font-unpacker

WORKDIR /fonts

ADD https://github.com/ButTaiwan/iansui/releases/download/v1.000/iansui.zip /tmp/iansui.zip

ADD https://github.com/jim60105/JimMonoTC/releases/download/v0.4.0/JimMonoTC-0.4.0-otf.zip /tmp/jimmonotc.zip

RUN unzip -uo /tmp/iansui.zip -d /fonts/iansui && \
    unzip -uo /tmp/jimmonotc.zip -d /fonts/jimmonotc

########################################
# Host runner stage
########################################
FROM base AS host-runner

COPY --chown=$UID:0 --chmod=775 base/host-runner /host-runner

WORKDIR /host-runner

# Setup host-runner script and symlinks
RUN bins=( \
    "flatpak" \
    # "podman" \
    "buildah" \
    "skopeo" \
    "docker" \
    "rpm-ostree" \
    "systemctl" \
    "xdg-open" \
    "kitty" \
    "waveterm" \
    "chrome" \
    "firefox" \
    "brave" \
    ); \
    for f in "${bins[@]}"; do \
    ln -s host-runner "/host-runner/$f";\
    done

########################################
# Final stage
########################################
FROM base AS final

# Create directories with correct permissions
ARG UID
RUN install -d -m 775 -o $UID -g 0 /licenses

# Copy licenses (OpenShift Policy)
COPY --chown=$UID:0 --chmod=775 LICENSE /licenses/Containerfile.LICENSE

# COPY host-runner
COPY --chown=$UID:0 --chmod=775 --from=host-runner /host-runner /usr/local/bin

# RUN mount cache for multi-arch: https://github.com/docker/buildx/issues/549#issuecomment-1788297892
ARG TARGETARCH
ARG TARGETVARIANT

# Make sure the cache is refreshed
ARG RELEASE

# Install utilities
RUN --mount=type=cache,id=dnf-$TARGETARCH$TARGETVARIANT,sharing=locked,target=/var/cache/dnf \
    dnf -y upgrade && \
    dnf -y install \
    xdg-utils \
    jq \
    zsh \
    vim \
    git-lfs

# Install gh-cli
RUN --mount=type=cache,id=dnf-$TARGETARCH$TARGETVARIANT,sharing=locked,target=/var/cache/dnf \
    dnf config-manager addrepo --from-repofile=https://cli.github.com/packages/rpm/gh-cli.repo && \
    dnf -y install gh --repo gh-cli

# Fonts
# Jim Mono TC already ships Cascadia Code and the Nerd Fonts icon set, so those
# monospace fonts are not installed separately. Noto Sans CJK stays for
# proportional CJK usage.
COPY --chown=$UID:0 --chmod=775 --from=font-unpacker /fonts /usr/local/share/fonts
RUN --mount=type=cache,id=dnf-$TARGETARCH$TARGETVARIANT,sharing=locked,target=/var/cache/dnf \
    dnf -y install \
    google-noto-sans-cjk-fonts \
    google-noto-color-emoji-fonts \
    hanamin-fonts

# Install os keyring
ENV GCM_CREDENTIAL_STORE=gpg
RUN --mount=type=cache,id=dnf-$TARGETARCH$TARGETVARIANT,sharing=locked,target=/var/cache/dnf \
    dnf -y install seahorse

# Install development tools
RUN --mount=type=cache,id=dnf-$TARGETARCH$TARGETVARIANT,sharing=locked,target=/var/cache/dnf \
    dnf -y install @development-tools @c-development openssl-devel cmake ninja-build pkg-config

# Install .NET
RUN --mount=type=cache,id=dnf-$TARGETARCH$TARGETVARIANT,sharing=locked,target=/var/cache/dnf \
    dnf -y install dotnet-sdk-10.0

# Install nodejs
RUN --mount=type=cache,id=dnf-$TARGETARCH$TARGETVARIANT,sharing=locked,target=/var/cache/dnf \
    dnf -y install nodejs nodejs-npm yarnpkg

# Install git-credential-manager
RUN curl -L https://raw.githubusercontent.com/git-ecosystem/git-credential-manager/main/build/install-from-source.sh | sh -s -- -y && \
    git-credential-manager configure && \
    rm -rf /git-credential-manager /root/.dotnet /dotnet-install.sh

# Install aria2
RUN --mount=type=cache,id=dnf-$TARGETARCH$TARGETVARIANT,sharing=locked,target=/var/cache/dnf \
    dnf -y install aria2

# Copy toolbox runners
COPY --chown=$UID:0 --chmod=775 base/runner /copy-to-host

# Input method
ENV XMODIFIERS=@im=fcitx

ARG VERSION
ARG RELEASE
LABEL name="jim60105/toolbx" \
    org.opencontainers.image.name="jim60105/toolbx" \
    # Authors for toolbox
    vendor="Fedora Project" \
    # Maintainer for this container image
    maintainer="jim60105" \
    # Containerfile source repository
    url="https://github.com/jim60105/toolbx" \
    version=${VERSION} \
    # This should be a number, incremented with each change
    release=${RELEASE} \
    io.k8s.display-name="toolbx" \
    summary="toolbx: My Personal Fedora Toolbox (Containerfile)" \
    description="Toolbx is a tool for Linux, which allows the use of interactive command line environments for software development and troubleshooting the host operating system, without having to install software on the host. These are my personal Fedora toolbox images, which I use for development and daily usage. For more information about this tool, please visit the following website: https://github.com/jim60105/toolbx" \
    license="GPL-3.0" \
    org.opencontainers.image.license="GPL-3.0"
