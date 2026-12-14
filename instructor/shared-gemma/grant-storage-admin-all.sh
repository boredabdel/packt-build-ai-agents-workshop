#!/usr/bin/env bash
set -euo pipefail

# Grants roles/storage.admin (and any extra roles specified) to ALL existing workshop
# participants in PROJECT_ID in a SINGLE atomic IAM policy update (~2s even for 40+ attendees).
#
# Automatically discovers every user:/group: currently holding roles/storage.objectAdmin
# or roles/run.admin on the project. You can also pass extra members as arguments.
#
# Usage:
#   ./grant-storage-admin-all.sh
#   ./grant-storage-admin-all.sh "user:extra@gmail.com"

PROJECT_ID="${PROJECT_ID:-workshops-playground}"
NEW_ROLES=(
  "roles/storage.admin"
  "roles/serviceusage.serviceUsageConsumer"
)

echo "Fetching current IAM policy for project '${PROJECT_ID}'..."
TMP_POLICY="$(mktemp /tmp/iam-policy-XXXXXX.json)"
trap 'rm -f "${TMP_POLICY}" "${TMP_POLICY}.updated"' EXIT

gcloud projects get-iam-policy "${PROJECT_ID}" --format=json > "${TMP_POLICY}"

python3 - "${TMP_POLICY}" "${TMP_POLICY}.updated" "${NEW_ROLES[*]}" "$@" <<'PY'
import json
import sys

in_path, out_path, roles_str = sys.argv[1], sys.argv[2], sys.argv[3]
extra_members = sys.argv[4:]
new_roles = roles_str.split()

with open(in_path, "r", encoding="utf-8") as f:
    policy = json.load(f)

bindings = policy.setdefault("bindings", [])

# Discover all existing workshop participants (users/groups with storage.objectAdmin or run.admin)
participants = set(extra_members)
for b in bindings:
    if b.get("role") in {"roles/storage.objectAdmin", "roles/run.admin"}:
        for m in b.get("members", []):
            if m.startswith(("user:", "group:")):
                participants.add(m)

if not participants:
    print("No existing user:/group: participants found with roles/storage.objectAdmin or roles/run.admin.")
    sys.exit(1)

print(f"Found {len(participants)} existing participant member(s):")
for m in sorted(participants):
    print(f"  - {m}")

for role in new_roles:
    binding = next((b for b in bindings if b.get("role") == role and not b.get("condition")), None)
    if binding is None:
        binding = {"role": role, "members": []}
        bindings.append(binding)
    existing = set(binding.get("members", []))
    added = sorted(participants - existing)
    binding["members"] = sorted(existing | participants)
    print(f"\nRole '{role}': adding {len(added)} member(s).")

with open(out_path, "w", encoding="utf-8") as f:
    json.dump(policy, f, indent=2)
PY

echo ""
echo "Applying atomic IAM policy update to '${PROJECT_ID}'..."
gcloud projects set-iam-policy "${PROJECT_ID}" "${TMP_POLICY}.updated" --quiet >/dev/null
echo "Done! All existing participants now have: ${NEW_ROLES[*]}"
