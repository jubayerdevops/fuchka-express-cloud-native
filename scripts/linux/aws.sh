#!/usr/bin/env bash
# The AWS CLI in a container, pointed at the AWS emulator on the shop VM.
set -euo pipefail
exec docker run --rm \
  -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY -e AWS_DEFAULT_REGION \
  amazon/aws-cli --endpoint-url "${AWS_ENDPOINT:-http://192.168.56.10:4566}" "$@"
