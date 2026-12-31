#!/usr/bin/env bash
# Review first. With no argument this prints the proposed permissions only.
# Run with --apply from an authorized Google Cloud Shell after reviewing.
set -euo pipefail
PROJECT=the-village-d7af4
EXPECTED_NUMBER=696766963629
REGION=us-east1
REPO_ID=1319527894
OWNER_ID=311860876
POOL=atv-release-2027
PROVIDER=github
DEPLOYER=atv-release-deployer
SA="$DEPLOYER@$PROJECT.iam.gserviceaccount.com"
WORKFLOW='onmaxxstudio/thevillage/.github/workflows/deploy-founding-village-backend.yml'
REF='refs/heads/release/founding-village-backend-2027'
PROJECT_NUMBER="$(gcloud projects describe "$PROJECT" --format='value(projectNumber)')"
[[ "$PROJECT_NUMBER" == "$EXPECTED_NUMBER" ]] || { echo 'Project number mismatch. Stopping.' >&2; exit 1; }
RUNTIME="$(gcloud functions describe createVillagePlusCheckout --gen2 --region="$REGION" --project="$PROJECT" --format='value(serviceConfig.serviceAccountEmail)')"
BUILD="$(gcloud functions describe createVillagePlusCheckout --gen2 --region="$REGION" --project="$PROJECT" --format='value(buildConfig.serviceAccount)')"
if [[ -z "$BUILD" ]]; then
  BUILD="$(gcloud builds get-default-service-account --region="$REGION" --project="$PROJECT" --format='value(serviceAccountEmail)')"
fi
BUILD="${BUILD##*/}"
[[ "$RUNTIME" == *@*.gserviceaccount.com && "$BUILD" == *@*.gserviceaccount.com ]] || { echo 'Could not verify existing runtime/build identities; no policy changes made.' >&2; exit 1; }
echo "Project: $PROJECT ($PROJECT_NUMBER)"
echo "Release identity: $SA"
echo "Allowed GitHub repository ID: $REPO_ID / owner ID: $OWNER_ID"
echo "Allowed workflow: $WORKFLOW@$REF (push only)"
echo "Proposed project roles: Cloud Functions Developer, Firebase Rules Admin, custom minimal Firebase project metadata read and Service Usage."
echo "Service Account User bindings: existing checkout runtime $RUNTIME and build $BUILD only."
echo 'No owner/editor roles, no private keys, no Stripe or app data changes.'
if [[ "${1:-}" != '--apply' ]]; then
  echo 'Review the proposed access, then rerun with --apply to authorize these persistent IAM changes.'
  exit 0
fi
read -rp 'Type AUTHORIZE to grant this restricted release access: ' approval
[[ "$approval" == AUTHORIZE ]] || { echo 'Cancelled.'; exit 1; }
# Require fresh dedicated objects rather than changing an existing identity.
if gcloud iam service-accounts describe "$SA" --project="$PROJECT" >/dev/null 2>&1; then
  echo 'Release service account already exists; stop and review before modifying.' >&2; exit 1
fi
if gcloud iam workload-identity-pools describe "$POOL" --location=global --project="$PROJECT" >/dev/null 2>&1; then
  echo 'Release identity pool already exists; stop and review before modifying.' >&2; exit 1
fi
gcloud services enable iam.googleapis.com iamcredentials.googleapis.com sts.googleapis.com cloudresourcemanager.googleapis.com --project="$PROJECT"
gcloud iam service-accounts create "$DEPLOYER" --display-name='Ask the Village restricted release deployer' --project="$PROJECT"
gcloud iam workload-identity-pools create "$POOL" --location=global --display-name='Ask the Village release identity' --project="$PROJECT"
gcloud iam workload-identity-pools providers create-oidc "$PROVIDER" --project="$PROJECT" --location=global --workload-identity-pool="$POOL" --display-name='Restricted GitHub release workflow' --issuer-uri='https://token.actions.githubusercontent.com' --attribute-mapping='google.subject=assertion.sub,attribute.repository_id=assertion.repository_id' --attribute-condition="assertion.repository_id == '$REPO_ID' && assertion.repository_owner_id == '$OWNER_ID' && assertion.ref == '$REF' && assertion.event_name == 'push' && assertion.workflow_ref == '$WORKFLOW@$REF'"
gcloud iam service-accounts add-iam-policy-binding "$SA" --project="$PROJECT" --role=roles/iam.workloadIdentityUser --member="principalSet://iam.googleapis.com/projects/$PROJECT_NUMBER/locations/global/workloadIdentityPools/$POOL/attribute.repository_id/$REPO_ID"
gcloud iam roles create atvReleaseMetadata --project="$PROJECT" --title='Ask the Village release metadata' --description='Project metadata and Service Usage for Firebase release CLI' --permissions='firebase.projects.get,serviceusage.services.get,serviceusage.services.list,serviceusage.services.use' --stage=GA
for ROLE in roles/cloudfunctions.developer roles/firebaserules.admin "projects/$PROJECT/roles/atvReleaseMetadata"; do
  gcloud projects add-iam-policy-binding "$PROJECT" --member="serviceAccount:$SA" --role="$ROLE" --condition=None --quiet >/dev/null
done
for ACCOUNT in $(printf '%s\n' "$RUNTIME" "$BUILD" | sort -u); do
  # Legacy Cloud Build service accounts cannot have IAM policies directly.
  # Stop rather than granting broader project-wide impersonation.
  if [[ "$ACCOUNT" == *@cloudbuild.gserviceaccount.com ]]; then
    echo 'Legacy managed Cloud Build identity detected; skipping direct binding.'; continue
  fi
  gcloud iam service-accounts add-iam-policy-binding "$ACCOUNT" --project="$PROJECT" --role=roles/iam.serviceAccountUser --member="serviceAccount:$SA" --quiet >/dev/null
done
echo 'Connection prepared. No private key was created.'
echo "Provider: projects/$PROJECT_NUMBER/locations/global/workloadIdentityPools/$POOL/providers/$PROVIDER"
echo "Service account: $SA"
echo 'Return to ChatGPT and say KEYLESS SETUP COMPLETE. Deployment is a separate verified workflow run.'
