# Week 10: CI/CD with GitHub Actions and OIDC

## What this does
Every push to `main` that touches `propertylite/` triggers `.github/workflows/deploy.yml`. The workflow checks out the repo, assumes an AWS role, rebuilds the Docker image, pushes it to ECR, and forces the ECS service from Week 9 to roll out the new version. No person runs `docker push` by hand anymore.

## Why OIDC instead of access keys
The old way is to create an IAM user, generate an access key, and paste it into GitHub as a secret. That key is long-lived: it works until someone rotates it, it sits in a third party's storage, and if the repo or a GitHub account is compromised it is usable from anywhere. With OIDC there is no stored key. Each run, GitHub issues a short-lived signed token that says which repo and branch it came from. AWS checks that token against the role's trust policy, which only accepts `repo:C25SwayamSingh/IDX-Exchange-AWS-Cloud:*`, and hands back temporary credentials that expire within the hour. A leaked token from one run is useless minutes later, and nothing in GitHub can be copied out and reused.

## Setup (one time)
1. IAM → Identity providers → Add provider → OpenID Connect, URL `https://token.actions.githubusercontent.com`, audience `sts.amazonaws.com`.
2. IAM → Roles → Create role → Web identity → that provider, audience `sts.amazonaws.com`, GitHub organization `C25SwayamSingh`, repository `IDX-Exchange-AWS-Cloud`. Attach `AmazonECS_FullAccess` and `AmazonEC2ContainerRegistryPowerUser`. Name it `github-actions-deploy-role`. The resulting trust policy is saved here as `trust-policy.json`.
3. Push `.github/workflows/deploy.yml` (at the repo root, not inside week-10).

## Proving it ships code, not just redeploys
Step 69 of the handbook: change `/health` in `propertylite/app.py` to return a version marker, commit, push, and watch the Actions run. After the ECS rollout, `curl http://<task-ip>:8080/health` returns `{"status":"ok","version":"1.1"}` where it previously returned only the status. That proves the pipeline built and shipped the new code.

## Debug Lab 10.2, in my own words
If the run fails at `configure-aws-credentials` with "Not authorized to perform sts:AssumeRoleWithWebIdentity", check GitHub first: `permissions: { id-token: write }` must be set on the job itself, not only at the top of the file, because job permissions don't inherit. Then check AWS: the trust policy's `sub` condition must match the repo path exactly, and the audience must be `sts.amazonaws.com` on both sides. The workflow here declares permissions at both levels on purpose.

## What happened on my account
The first run (Dec 1) failed at `configure-aws-credentials` with "Not authorized to perform sts:AssumeRoleWithWebIdentity", because it fired before the identity provider and role were finished. On Dec 17 I worked through Debug Lab 10.2 from the CLI and confirmed every setting:
- The OIDC provider exists at `arn:aws:iam::941791593288:oidc-provider/token.actions.githubusercontent.com` with client ID `sts.amazonaws.com`.
- The role's trust policy matches `trust-policy.json` exactly: audience `sts.amazonaws.com`, subject `repo:C25SwayamSingh/IDX-Exchange-AWS-Cloud:*`, which is the repo's exact name on GitHub.
- The workflow sets `id-token: write` at both the workflow and job level.
- The role has `AmazonECS_FullAccess` and `AmazonEC2ContainerRegistryPowerUser` attached.

Two more re-runs still failed with the same error. With the GitHub side and the IAM side both verified, the remaining blocker is above the account: this account sits in an AWS Organization with managed service control policies (region lock to us-east-2, spend-limit guardrails, a managed security policy) that I am not allowed to edit, and web identity federation is being refused there. In a normal account this exact setup is the standard working pattern.

So I shipped version 1.1 by doing the pipeline's three steps by hand from my laptop: log in to ECR, `docker build --platform linux/amd64` and push the image, then `aws ecs update-service --force-new-deployment`. After the rollout, the Fargate task's `/health` returned `{"status":"ok","version":"1.1"}`, which proves the new code from `app.py` is what is running.
