#!/usr/bin/env bash
# Make sure the AWS emulator (moto) runs on the shop VM, and that the Terraform
# state backend exists: S3 bucket for the state + DynamoDB table for the lock.
# Safe to run again and again (idempotent).
set -euo pipefail
cd "$(dirname "$0")"

ENDPOINT="${AWS_ENDPOINT:-http://192.168.56.10:4566}"
BUCKET=fuchka-express-tfstate
TABLE=fuchka-express-tf-locks

if ! docker ps --format '{{.Names}}' | grep -qx aws-emulator; then
  echo "==> Starting the AWS emulator (moto) on port 4566"
  docker rm -f aws-emulator >/dev/null 2>&1 || true
  docker run -d --name aws-emulator --restart unless-stopped -p 4566:5000 motoserver/moto:latest
fi

for i in $(seq 1 30); do
  curl -fsS -o /dev/null "$ENDPOINT/moto-api/" && break
  sleep 1
done
echo "==> AWS emulator is up at $ENDPOINT"

if bash aws.sh s3api head-bucket --bucket "$BUCKET" >/dev/null 2>&1; then
  echo "==> State bucket $BUCKET exists"
else
  echo "==> Creating state bucket $BUCKET (versioned)"
  bash aws.sh s3api create-bucket --bucket "$BUCKET" \
    --create-bucket-configuration LocationConstraint="$AWS_DEFAULT_REGION"
  bash aws.sh s3api put-bucket-versioning --bucket "$BUCKET" \
    --versioning-configuration Status=Enabled
fi

if bash aws.sh dynamodb describe-table --table-name "$TABLE" >/dev/null 2>&1; then
  echo "==> Lock table $TABLE exists"
else
  echo "==> Creating lock table $TABLE"
  bash aws.sh dynamodb create-table --table-name "$TABLE" \
    --attribute-definitions AttributeName=LockID,AttributeType=S \
    --key-schema AttributeName=LockID,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST >/dev/null
fi
