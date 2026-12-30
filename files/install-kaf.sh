#!/usr/bin/env bash

set -o errexit -o nounset -o pipefail

# Setup package versions - this list is derived from https://github.com/hmrc/telemetry-terraform/blob/main/modules/core-buckets/locals.tf#L27
KAF_VERSION="v1.0.0"
KAF_ZIP="kaf-installer-${KAF_VERSION}.sh.zip"
ARTIFACTS_BUCKET="telemetry-internal-base-build-container-artifacts"
WORKDIR="$(mktemp --directory)"

trap 'rm --recursive --force "${WORKDIR}"' EXIT

# Disable man-db triggers to speed up apt operations
echo "Disabling man-db triggers"
rm --recursive --force /var/lib/man-db/auto-update
mkdir --parents /etc/dpkg/dpkg.cfg.d
echo "path-exclude=/usr/share/man/*" > /etc/dpkg/dpkg.cfg.d/exclude-man-pages
export DEBIAN_FRONTEND=noninteractive
dpkg --configure --pending --no-triggers
sed --in-place 's|http://|https://|g' /etc/apt/sources.list.d/debian.sources
apt-get update
apt-get install --no-install-recommends --assume-yes awscli gpg unzip wget

wget -qO - https://packages.adoptium.net/artifactory/api/gpg/key/public | gpg --dearmor | tee /etc/apt/trusted.gpg.d/adoptium.gpg > /dev/null
echo "deb https://packages.adoptium.net/artifactory/deb $(awk -F= '/^VERSION_CODENAME/{print$2}' /etc/os-release) main" | tee /etc/apt/sources.list.d/adoptium.list

# Helper: download <artifact> and <artifact>.sha256 from the artifacts bucket into WORKDIR and verify the checksum:
fetch_and_verify() {
  echo "Fetch, and verify '${1}'"
  local file="${WORKDIR}/${1}"
  aws s3 cp --only-show-errors "s3://${ARTIFACTS_BUCKET}/${1}" "${file}"
  aws s3 cp --only-show-errors "s3://${ARTIFACTS_BUCKET}/${1}.sha256" "${file}.sha256"
  local expected
  expected="$(awk 'NR==1 {print $1}' "${file}.sha256")"
  [[ "${expected}" =~ ^[0-9a-fA-F]{64}$ ]] || { echo "Expected checksum for ${1} is not a valid SHA-256: '${expected:0:80}'" >&2; exit 1; }
  echo "${expected}  ${file}" | sha256sum --check --status || { echo "Checksum mismatch for ${1}" >&2; exit 1; }
}

export AWS_REGION="${AWS_REGION:-eu-west-2}"   # assumes the bucket is in London
aws sts get-caller-identity

fetch_and_verify "${KAF_ZIP}"
unzip -o "${WORKDIR}/${KAF_ZIP}" -d /usr/bin
chmod +x "/usr/bin/kaf-installer.sh"
/usr/bin/kaf-installer.sh --version "${KAF_VERSION}" --install-dir "/usr/bin"
echo "Installed version: '$(kaf --version)'"
echo
