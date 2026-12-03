#!/usr/bin/env bash
set -euo pipefail

: "${CODEBUILD_SRC_DIR:?}"
: "${LAB_ROOT:?}"
: "${ARTIFACT_BUCKET:?}"
: "${TEST_KEY_NAME:?}"
: "${DEPLOY_AMI_ID:?}"
: "${DEPLOY_SSH_CIDR:?}"
: "${AWS_DEFAULT_REGION:?}"
: "${CODEBUILD_BUILD_NUMBER:?}"

lab_dir="$CODEBUILD_SRC_DIR/$LAB_ROOT"
templates="$lab_dir/Lab1/cloudformation"
pipeline="$lab_dir/Lab2/cloudformation/pipeline.yaml"
artifacts="$CODEBUILD_SRC_DIR/.lab2-artifacts"
taskcat_project=$(mktemp -d)

mkdir -p "$artifacts"
cfn-lint --regions "$AWS_DEFAULT_REGION" --template "$pipeline" "$templates/template.yaml" "$templates"/modules/*.yaml

aws cloudformation package \
  --template-file "$templates/template.yaml" \
  --s3-bucket "$ARTIFACT_BUCKET" \
  --s3-prefix nested \
  --output-template-file "$artifacts/packaged.yaml"

cp "$artifacts/packaged.yaml" "$taskcat_project/packaged.yaml"
cd "$taskcat_project"
python - "$artifacts/deployment-parameters.json" <<'PY'
import json
import os
import sys
from pathlib import Path

region = os.environ["AWS_DEFAULT_REGION"]
bucket = os.environ["ARTIFACT_BUCKET"]
key_name = os.environ["TEST_KEY_NAME"]
ami_id = os.environ["DEPLOY_AMI_ID"]
deployment_config = {
    "Parameters": {
        "NamePrefix": "nt548-lab2-cfn",
        "KeyName": key_name,
        "AmiId": ami_id,
        "SshCidr": os.environ["DEPLOY_SSH_CIDR"],
    },
}
Path(sys.argv[1]).write_text(json.dumps(deployment_config, indent=2), encoding="utf-8")

test_config = {
    "project": {
        "name": f"nt548-lab2-{os.environ['CODEBUILD_BUILD_NUMBER']}",
        "regions": [region],
        "s3_bucket": bucket.removesuffix(f"-{region}"),
        "s3_regional_buckets": True,
        "s3_object_acl": "bucket-owner-full-control",
        "package_lambda": False,
    },
    "tests": {
        "network-and-hosts": {
            "template": "packaged.yaml",
            "parameters": {
                "NamePrefix": "nt548-lab2-test",
                "KeyName": key_name,
                "AmiId": ami_id,
                "SshCidr": "192.0.2.10/32",
            },
        }
    },
}
Path(".taskcat.yml").write_text(json.dumps(test_config, indent=2), encoding="utf-8")
PY

taskcat test run --lint-disable --output-directory "$artifacts/taskcat"
