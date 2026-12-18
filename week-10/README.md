# Week 10: CI/CD with GitHub Actions and OIDC

## What this does
Every push to `main` that touches `propertylite/` triggers `.github/workflows/deploy.yml`. The workflow checks out the repo, assumes an AWS role, rebuilds the Docker image, pushes it to ECR, and forces the ECS service from Week 9 to roll out the new version. That's how it's designed to work. On my account the run fails at the AWS login step, which is covered below. For the capstone I pointed this same workflow at the capstone's ECR repo, cluster and service, and its run on Dec 17 failed at the same login step.

## Why OIDC instead of access keys
The old way is to create an IAM user, generate an access key, and paste it into GitHub as a secret. That key is long-lived: it works until someone rotates it, it sits in a third party's storage, and if the repo or a GitHub account is compromised it is usable from anywhere. With OIDC there is no stored key. Each run, GitHub issues a short-lived signed token that says which repo and branch it came from. AWS checks that token against the role's trust policy, which only accepts `repo:C25SwayamSingh/IDX-Exchange-AWS-Cloud:*`, and hands back temporary credentials that expire within the hour. A leaked token from one run is useless minutes later, and nothing in GitHub can be copied out and reused.

## Setup (one time)
1. IAM → Identity providers → Add provider → OpenID Connect, URL `https://token.actions.githubusercontent.com`, audience `sts.amazonaws.com`.
2. IAM → Roles → Create role → Web identity → that provider, audience `sts.amazonaws.com`, GitHub organization `C25SwayamSingh`, repository `IDX-Exchange-AWS-Cloud`. Attach `AmazonECS_FullAccess` and `AmazonEC2ContainerRegistryPowerUser`. Name it `github-actions-deploy-role`. The trust policy the role uses is saved here as `trust-policy.json`.
3. Push `.github/workflows/deploy.yml` (at the repo root, not inside week-10).

## Proving it ships code, not just redeploys
Step 69 of the handbook: change `/health` in `propertylite/app.py` to return a version marker, commit, push, and let the Actions run ship it. I made the change (`version="1.1"`) and pushed it, but the run failed at the AWS login step (see below), so the pipeline never shipped it. I deployed 1.1 by hand with the same steps instead, and `/health` then returned `{"status":"ok","version":"1.1"}` where it previously returned only the status.

## Debug Lab 10.2, in my own words
If the run fails at `configure-aws-credentials` with "Not authorized to perform sts:AssumeRoleWithWebIdentity", check GitHub first: the job must get `id-token: write`. The handbook's top suspect is declaring it only at the top of the file. GitHub does apply top-level permissions to every job, but a job with its own `permissions` block replaces them, so declaring it on the job itself is the safe habit. Then check AWS: the trust policy's `sub` condition must match the repo path exactly, and the audience must be `sts.amazonaws.com` on both sides. The workflow here declares permissions at both levels on purpose.

## What happened on my account
The first run (Dec 1) failed at `configure-aws-credentials` with "Not authorized to perform sts:AssumeRoleWithWebIdentity". It fired while I was still creating the identity provider and role, so on Dec 17 I worked through Debug Lab 10.2 from the CLI and confirmed every setting:
- The OIDC provider exists at `arn:aws:iam::941791593288:oidc-provider/token.actions.githubusercontent.com` with client ID `sts.amazonaws.com`.
- The role's trust policy matches `trust-policy.json` exactly: audience `sts.amazonaws.com`, subject `repo:C25SwayamSingh/IDX-Exchange-AWS-Cloud:*`, which is the repo's exact name on GitHub.
- The workflow sets `id-token: write` at both the workflow and job level.
- The role has `AmazonECS_FullAccess` and `AmazonEC2ContainerRegistryPowerUser` attached.

Two more re-runs still failed with the same error. With every setting on the GitHub side and the IAM side checked, the most likely remaining blocker is above my account: it sits in an AWS Organization with managed policies (a region lock to us-east-2, spend-limit guardrails, and a managed security policy) that I can't edit or fully inspect from this account, so I can't confirm which rule refuses the login. In a normal account, this setup is the standard pattern.

So I shipped version 1.1 by doing the pipeline's three steps by hand from my laptop: log in to ECR, `docker build --platform linux/amd64` and push the image, then `aws ecs update-service --force-new-deployment`. After the rollout, the Fargate task's `/health` returned `{"status":"ok","version":"1.1"}`, which proves the new code from `app.py` is what is running.
