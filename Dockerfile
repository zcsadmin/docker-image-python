ARG PYTHON_VERSION=3.14
ARG DEBIAN_VERSION=bookworm

#
# Base image
#
FROM python:${PYTHON_VERSION}-slim-${DEBIAN_VERSION} AS base

# Apply Debian security updates on top of the upstream image: upstream is rebuilt
# only from time to time, so its system packages lag behind the fixes (AP-5698).
RUN set -ex; apt-get update && \
    apt-get upgrade -y --no-install-recommends && \
    rm -rf /var/lib/apt/lists/*

# Upgrade pip as well: the libraries it vendors (urllib3, msgpack) get security
# fixes before upstream ships a newer pip (AP-5698).
RUN pip install --no-cache-dir --disable-pip-version-check --root-user-action=ignore --upgrade pip

ARG DOCKER_USER=bob
ARG DOCKER_GROUP=bob

# Persist runtime metadata used by fix-perm.sh in downstream images
ENV DOCKER_USER=${DOCKER_USER} \
    DOCKER_GROUP=${DOCKER_GROUP}

# Add normal user that will use the container
RUN set -ex; addgroup --gid 1000 ${DOCKER_GROUP} && \
    adduser --ingroup ${DOCKER_GROUP} --uid 1000 --disabled-password ${DOCKER_USER} 

# Create app directory
RUN mkdir /app && \
    chown -R ${DOCKER_USER}:${DOCKER_GROUP} /app

# Set working directory
WORKDIR /app

# Add pip installed binary directory to PATH
ENV PATH="/home/${DOCKER_USER}/.local/bin:${PATH}"

# Run as normal user
USER ${DOCKER_USER}

#
# Dev image
#
FROM base AS dev

# Add fix-perm.sh script to image
USER 0
COPY ./fix-perm.sh /fix-perm.sh
RUN chmod +x /fix-perm.sh

USER ${DOCKER_USER}

# Set entrypoint so the container will run without doing anything
ENTRYPOINT ["/bin/sleep", "infinity"]

FROM base AS dist

#
# Image with torch-cpu library installed
#
FROM base AS torch-cpu

ARG TORCH_VERSION

# Install torch cpu
RUN pip install --prefix "/home/${DOCKER_USER}/.local" --no-cache-dir --disable-pip-version-check torch==${TORCH_VERSION} --index-url https://download.pytorch.org/whl/cpu

