#!/usr/bin/env bash
set -euo pipefail
: "${CATALOG_BUCKET:?}" "${CATALOG_PREFIX:=catalog/}" "${STORE_CODE:?}"
WORK=/tmp/catalog-${STORE_CODE}; rm -rf "$WORK"; mkdir -p "$WORK"
aws s3 sync "s3://${CATALOG_BUCKET}/${CATALOG_PREFIX}" "$WORK" --only-show-errors
php bin/magento app:config:import || true
# Replace with your PIM/import extension command. Starter assumes CSV exists.
if [[ -f "$WORK/products.csv" ]]; then php bin/magento import:products "$WORK/products.csv"; fi
php bin/magento cache:flush
