# Measured results

Every script appends one line here when it runs, so these numbers come from real runs, not estimates.

- build from scratch (up.sh): 4 min 36 s, v2.0 live at http://propertylite-alb-1541333023.us-east-2.elb.amazonaws.com
- deploy of v2.0 (deploy.sh): rollout COMPLETED in 199 s, 78 requests during rollout, 0 failed
- DR drill (dr-drill.sh): lost us-east-2a; 50 requests during the drill, 0 failed; back to 2 healthy tasks after 72 s
- secrets demo (secrets-demo.sh): no key 401, wrong key 401, key from Secrets Manager 200, key in image settings: no, files in /app with the key: 0
- DR drill (dr-drill.sh): lost us-east-2a; 30 requests during the drill, 0 failed; back to 2 healthy tasks after 45 s
- secrets demo (secrets-demo.sh): no key 401, wrong key 401, key from Secrets Manager 200, key in image settings: no, files in /app with the key: 0
- deploy of v2.1 (deploy.sh): rollout COMPLETED in 202 s, 78 requests during rollout, 0 failed
- DR drill (dr-drill.sh): lost us-east-2a; 34 requests during the drill, 0 failed; back to 2 healthy tasks after 51 s
- secrets demo (secrets-demo.sh): no key 401, wrong key 401, key from Secrets Manager 200, key in image settings: no, files in /app with the key: 0
- deploy of v2.1 (deploy.sh): rollout COMPLETED in 178 s, 69 requests during rollout, 0 failed
- DR drill (dr-drill.sh): lost us-east-2a; 38 requests during the drill, 0 failed; back to 2 healthy tasks after 58 s
- secrets demo (secrets-demo.sh): no key 401, wrong key 401, key from Secrets Manager 200, key in image settings: no, files in /app with the key: 0
- deploy of v2.1 (deploy.sh): rollout COMPLETED in 179 s, 69 requests during rollout, 0 failed
