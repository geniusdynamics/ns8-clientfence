#!/bin/bash

#
# Copyright (C) 2023 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

# Terminate on error
set -e

# Prepare variables for later use
images=()
# The image will be pushed to GitHub container registry
repobase="${REPOBASE:-ghcr.io/geniusdynamics}"
# Configure the image name
reponame="clientfence"
# Node.js 25+ no longer ships Corepack, install it from npm
# renovate: datasource=npm packageName=corepack
corepack_version=0.36.0
# renovate: datasource=docker packageName=docker.io/library/php
PHP_VERSION=8.5.12-apache
# renovate: datasource=docker packageName=docker.io/library/mariadb
MARIADB_VERSION=11.8.10
# renovate: datasource=github-releases packageName=cPFence/clientfence
CLIENTFENCE_VERSION=1.0.68

# ClientFence has no published container image, so the application is shipped
# inside the module image. The same image runs the module agent and the
# ClientFence container (see imageroot/systemd/user/clientfence-app.service):
# the agent only makes it a data carrier, and this way there is a single image
# to publish.
container=$(buildah from docker.io/library/php:${PHP_VERSION})

echo "Install the PHP extensions ClientFence needs..."
buildah run "${container}" sh -c '
set -e
apt-get update
apt-get install -y --no-install-recommends \
    ca-certificates curl libfreetype6-dev libicu-dev libjpeg62-turbo-dev \
    libonig-dev libpng-dev libzip-dev unzip zlib1g-dev
# Build only the extensions the base image does not already provide, so an
# upstream image that starts shipping one of them does not break the build.
# Zend OPcache is deliberately not listed: the official PHP image already
# compiles it in, and ext/opcache is always built statically, so
# "docker-php-ext-install opcache" fails on "make install" with
# "cp: cannot stat modules/*".
missing_exts=""
for ext in gd intl pdo_mysql zip; do
    php -m | grep -qix "${ext}" || missing_exts="${missing_exts} ${ext}"
done
if [ -n "${missing_exts}" ]; then
    case " ${missing_exts} " in
    *" gd "*) docker-php-ext-configure gd --with-freetype --with-jpeg ;;
    esac
    docker-php-ext-install ${missing_exts}
fi
a2enmod rewrite headers
apt-get clean
rm -rf /var/lib/apt/lists/*
'

echo "Add the PHP settings..."
php_ini=$(mktemp)
cat >"${php_ini}" <<'EOF'
; ClientFence uploads (ticket attachments, imports) and imports need more
; than the PHP defaults
memory_limit = 256M
upload_max_filesize = 64M
post_max_size = 64M
max_execution_time = 300
opcache.enable = 1
opcache.memory_consumption = 128
opcache.max_accelerated_files = 20000
opcache.validate_timestamps = 0
EOF
buildah add "${container}" "${php_ini}" /usr/local/etc/php/conf.d/clientfence.ini
rm -f "${php_ini}"

echo "Add ClientFence ${CLIENTFENCE_VERSION}..."
appdir=$(mktemp -d)
# The version may come with its v prefix from Renovate
clientfence_version="${CLIENTFENCE_VERSION#v}"
curl -fsSL -o "${appdir}/clientfence.zip" \
    "https://github.com/cPFence/clientfence/releases/download/v${clientfence_version}/clientfence-${clientfence_version}.zip"
python3 -m zipfile -e "${appdir}/clientfence.zip" "${appdir}/tree"
buildah add "${container}" "${appdir}/tree" /opt/clientfence
# Read by the entrypoint to keep the application volume in step with the image
printf '%s\n' "${clientfence_version}" >"${appdir}/version"
buildah add "${container}" "${appdir}/version" /opt/clientfence-version
rm -rf "${appdir}"

# Seeds the application volume from /opt/clientfence and keeps it in step with
# the image at every start
buildah add "${container}" imageroot/bin/clientfence-entrypoint /usr/local/bin/clientfence-entrypoint
buildah run "${container}" chmod 0755 /usr/local/bin/clientfence-entrypoint

# Reuse existing nodebuilder-clientfence container, to speed up builds
if ! buildah containers --format "{{.ContainerName}}" | grep -q nodebuilder-clientfence; then
	echo "Pulling NodeJS runtime..."
	buildah from --name nodebuilder-clientfence -v "${PWD}:/usr/src:Z" docker.io/library/node:26.13.1-slim
	buildah run nodebuilder-clientfence sh -c "npm install -g corepack@${corepack_version} && corepack enable"
fi

echo "Build static UI files with node..."
buildah run \
	--workingdir=/usr/src/ui \
	--env="NODE_OPTIONS=--openssl-legacy-provider" \
	nodebuilder-clientfence \
	sh -c "yarn install && yarn build"

# Add imageroot directory to the container image
buildah add "${container}" imageroot /imageroot
buildah add "${container}" ui/dist /ui
# Setup the entrypoint, ask to reserve one TCP port with the label and set a rootless container
# rootfull=0 === rootless container
# tcp-ports-demand=1 number of tcp Port to reserve , 1 is the minimum, can be udp or tcp
buildah config --entrypoint=/ \
	--label="org.nethserver.authorizations=traefik@node:routeadm" \
	--label="org.nethserver.tcp-ports-demand=1" \
	--label="org.nethserver.rootfull=0" \
	--label="org.nethserver.min-core=3.20.1" \
	--label="org.nethserver.images=docker.io/mariadb:${MARIADB_VERSION}" \
	"${container}"
# Commit the image
buildah commit "${container}" "${repobase}/${reponame}"

# Append the image URL to the images array
images+=("${repobase}/${reponame}")

#
# NOTICE:
#
# It is possible to build and publish multiple images.
#
# 1. create another buildah container
# 2. add things to it and commit it
# 3. append the image url to the images array
#

#
# Setup CI when pushing to Github.
# Warning! docker::// protocol expects lowercase letters (,,)
if [[ -n "${CI}" ]]; then
	# Set output value for Github Actions
	printf "images=%s\n" "${images[*],,}" >> "${GITHUB_OUTPUT}"
else
	# Just print info for manual push
	printf "Publish the images with:\n\n"
	for image in "${images[@],,}"; do printf "  buildah push %s docker://%s:%s\n" "${image}" "${image}" "${IMAGETAG:-latest}" ; done
	printf "\n"
fi
