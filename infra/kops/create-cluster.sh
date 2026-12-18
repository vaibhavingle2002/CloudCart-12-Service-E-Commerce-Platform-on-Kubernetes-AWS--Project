#!/bin/bash
# Creates a kOps (gossip DNS) Kubernetes cluster on AWS.
# Run on an EC2 "kOps server" that has an IAM role with admin permissions.
# Prerequisite: ssh-keygen, then: cp ~/.ssh/id_rsa.pub my-keypair.pub
set -euo pipefail

BUCKET="${BUCKET:?export BUCKET=<globally-unique-name>.k8s.local}"
CLUSTER="${CLUSTER:-cloudcart.k8s.local}"
REGION="${REGION:-ap-south-1}"
NODE_SIZE="${NODE_SIZE:-m7i-flex.large}"

curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
wget https://github.com/kubernetes/kops/releases/download/v1.32.0/kops-linux-amd64
chmod +x kops-linux-amd64 kubectl
mv kubectl /usr/local/bin/kubectl
mv kops-linux-amd64 /usr/local/bin/kops

aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
  --create-bucket-configuration LocationConstraint="$REGION"
aws s3api put-bucket-versioning --bucket "$BUCKET" --region "$REGION" \
  --versioning-configuration Status=Enabled

export KOPS_STATE_STORE="s3://$BUCKET"

kops create cluster --name="$CLUSTER" \
  --zones="${REGION}a,${REGION}b" \
  --control-plane-count=1 --control-plane-size="$NODE_SIZE" \
  --node-count=2 --node-size="$NODE_SIZE" \
  --node-volume-size=50 --control-plane-volume-size=50 \
  --ssh-public-key=my-keypair.pub \
  --networking=calico

kops update cluster --name "$CLUSTER" --yes --admin
kops validate cluster --wait 10m
