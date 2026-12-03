#!/usr/bin/env bash

set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
temp="$(mktemp -d)"
trap 'rm -rf "${temp}"' EXIT

workflow_step() {
  awk -v name="$2" '
    $0 == "      - name: " name { found = 1; next }
    found && /        run: \|/ { script = 1; next }
    script && NF && !/^          / { exit }
    script { print substr($0, 11) }
  ' "$1"
}

ci="${repo}/.github/workflows/ci_depac.yml"
protect="${repo}/.github/workflows/protect-main.yml"

gh() {
  if [[ -n "${GH_CALLS:-}" ]]; then
    printf '%s\n' "$*" >> "${GH_CALLS}"
  fi
  if [[ "$1" == api ]]; then
    if [[ "${GH_API_FAILURE:-false}" == true ]]; then
      return 1
    fi
    if [[ "${2:-}" == --method ]]; then
      return 0
    fi
    if [[ -n "${GH_RESPONSE_FILE:-}" ]]; then
      cat "${GH_RESPONSE_FILE}"
    else
      printf '%s\n' "${GH_RESPONSE}"
    fi
  elif [[ "$1" == pr && "$2" == merge && -n "${GH_MERGED_RESPONSE:-}" ]]; then
    printf '%s\n' "${GH_MERGED_RESPONSE}" > "${GH_RESPONSE_FILE}"
  fi
}
sleep() { :; }
export -f gh sleep
export GITHUB_REPOSITORY="example/DepAC" GITHUB_SHA="merged-sha"
export PR_NUMBER=1
export HEAD_REPOSITORY="${GITHUB_REPOSITORY}"
export GITHUB_OUTPUT="${temp}/output"

: > "${GITHUB_OUTPUT}"
PR_NUMBER='' bash -e -o pipefail -c "$(workflow_step "${ci}" "Resolve automation PR")"
grep -Fxq "checkout_ref=${GITHUB_SHA}" "${GITHUB_OUTPUT}"

for branch in ci/version-bump-1.2.3 main; do
  if [[ "${branch}" == main ]]; then base=develop; else base=main; fi
  response="$(jq -nc --arg branch "${branch}" --arg base "${base}" '{
    state: "open", merged_at: null, mergeable: true, merge_commit_sha: "test-merge-sha",
    base: {ref: $base}, head: {ref: $branch, sha: "merged-sha", repo: {full_name: "example/DepAC"}}
  }')"
  : > "${GITHUB_OUTPUT}"
  GH_RESPONSE="${response}" GITHUB_REF_NAME="${branch}" \
    bash -e -o pipefail -c "$(workflow_step "${ci}" "Resolve automation PR")"
  grep -Fxq 'checkout_ref=test-merge-sha' "${GITHUB_OUTPUT}"
  grep -Fxq "source=${branch}" "${GITHUB_OUTPUT}"
  if [[ "${branch}" != main ]]; then
    GH_RESPONSE="${response}" GITHUB_REF_NAME="${branch}" \
      bash -e -o pipefail -c "$(workflow_step "${protect}" "Resolve dispatched bump PR")"
    grep -Fxq "head_ref=${branch}" "${GITHUB_OUTPUT}"
    grep -Fxq 'status_sha=test-merge-sha' "${GITHUB_OUTPUT}"
    for change in '.head.repo.full_name = "fork/DepAC"' '.merge_commit_sha = null'; do
      invalid="$(jq "${change}" <<< "${response}")"
      if GH_RESPONSE="${invalid}" GITHUB_REF_NAME="${branch}" \
        bash -e -o pipefail -c "$(workflow_step "${protect}" "Resolve dispatched bump PR")"; then
        echo "ERROR: unsafe source status context was accepted: ${change}" >&2
        exit 1
      fi
    done
  fi

  for change in '.head.sha = "stale-sha"' '.head.repo.full_name = "fork/DepAC"' \
    '.head.ref = "feature/example"' '.mergeable = false' \
    '.state = "closed"'; do
    invalid="$(jq "${change}" <<< "${response}")"
    if GH_RESPONSE="${invalid}" GITHUB_REF_NAME="${branch}" \
      bash -e -o pipefail -c "$(workflow_step "${ci}" "Resolve automation PR")"; then
      echo "ERROR: unsafe automation context was accepted: ${change}" >&2
      exit 1
    fi
  done
done

for invalid_number in invalid 0 '1/../../other'; do
  if PR_NUMBER="${invalid_number}" \
    bash -e -o pipefail -c "$(workflow_step "${ci}" "Resolve automation PR")"; then
    echo "ERROR: invalid automation PR number was accepted" >&2
    exit 1
  fi
done

export GH_RESPONSE_FILE="${temp}/pr.json" GH_CALLS="${temp}/gh-calls"
export SOURCE_BRANCH=ci/version-bump-1.2.3
open_pr='{"state":"open","merged_at":null,"base":{"ref":"main"},"head":{"sha":"merged-sha","ref":"ci/version-bump-1.2.3","repo":{"full_name":"example/DepAC"}}}'
export GH_MERGED_RESPONSE
GH_MERGED_RESPONSE="$(jq '.state = "closed" | .merged_at = "2026-12-01" | .merge_commit_sha = "release-sha"' <<< "${open_pr}")"
printf '%s\n' "${open_pr}" > "${GH_RESPONSE_FILE}"
: > "${GITHUB_OUTPUT}"
bash -e -o pipefail -c "$(workflow_step "${ci}" "Merge validated automation PR")"
grep -Fxq 'merge_sha=release-sha' "${GITHUB_OUTPUT}"
grep -Fq -- '--auto --merge --match-head-commit merged-sha' "${GH_CALLS}"
: > "${GH_CALLS}"
bash -e -o pipefail -c "$(workflow_step "${ci}" "Merge validated automation PR")"
if grep -q '^pr merge ' "${GH_CALLS}"; then
  echo "ERROR: already merged PR was merged again" >&2
  exit 1
fi
for change in '.head.sha = "changed-sha"' '.base.ref = "other-branch"'; do
  jq "${change}" <<< "${open_pr}" > "${GH_RESPONSE_FILE}"
  if bash -e -o pipefail -c "$(workflow_step "${ci}" "Merge validated automation PR")"; then
    echo "ERROR: PR changed after validation was merged" >&2
    exit 1
  fi
done
printf '%s\n' "${open_pr}" > "${GH_RESPONSE_FILE}"
unset GH_MERGED_RESPONSE
if bash -e -o pipefail -c "$(workflow_step "${ci}" "Merge validated automation PR")"; then
  echo "ERROR: unmerged PR was treated as successfully merged" >&2
  exit 1
fi
unset GH_RESPONSE_FILE
: > "${GH_CALLS}"
BUMP_BRANCH=ci/version-bump-1.2.3 \
  bash -e -o pipefail -c "$(workflow_step "${ci}" "Dispatch bump PR validation")"
grep -Fxq 'workflow run protect-main.yml --repo example/DepAC --ref ci/version-bump-1.2.3 -f automation_pr=1' "${GH_CALLS}"
grep -Fxq 'workflow run ci_depac.yml --repo example/DepAC --ref ci/version-bump-1.2.3 -f automation_pr=1' "${GH_CALLS}"
bash -e -o pipefail -c "$(workflow_step "${ci}" "Dispatch synchronization PR validation")"
grep -Fxq 'workflow run ci_depac.yml --repo example/DepAC --ref main -f automation_pr=1' "${GH_CALLS}"

export STATUS_SHA=test-merge-sha GITHUB_SERVER_URL=https://github.com GITHUB_RUN_ID=123
for result in success failure skipped cancelled; do
  : > "${GH_CALLS}"
  results="$(jq -nc --arg result "${result}" '{
    lint: {result: "success"}, build: {result: $result},
    test: {result: $result}, coverage: {result: $result}
  }')"
  VALIDATION_RESULTS="${results}" \
    bash -e -o pipefail -c "$(workflow_step "${ci}" "Report automation validation results")"
  if [[ "${result}" == success ]]; then state=success; else state=failure; fi
  test "$(wc -l < "${GH_CALLS}")" -eq 4
  for context in lint build test coverage; do
    if [[ "${context}" == lint ]]; then expected_state=success; else expected_state="${state}"; fi
    grep -Fq "api --method POST repos/example/DepAC/statuses/test-merge-sha -f context=${context} -f state=${expected_state} " "${GH_CALLS}"
  done
  grep -Fq 'target_url=https://github.com/example/DepAC/actions/runs/123' "${GH_CALLS}"

  : > "${GH_CALLS}"
  VALIDATION_RESULT="${result}" \
    bash -e -o pipefail -c "$(workflow_step "${protect}" "Report automation source validation")"
  test "$(wc -l < "${GH_CALLS}")" -eq 1
  grep -Fq "api --method POST repos/example/DepAC/statuses/test-merge-sha -f context=allow-only-develop -f state=${state} " "${GH_CALLS}"
done
if GH_API_FAILURE=true VALIDATION_RESULTS="${results}" \
  bash -e -o pipefail -c "$(workflow_step "${ci}" "Report automation validation results")"; then
  echo "ERROR: failed status publication was treated as successful" >&2
  exit 1
fi
if GH_API_FAILURE=true VALIDATION_RESULT=success \
  bash -e -o pipefail -c "$(workflow_step "${protect}" "Report automation source validation")"; then
  echo "ERROR: failed source status publication was treated as successful" >&2
  exit 1
fi
unset GH_CALLS

for branch in develop ci/version-bump-1.2.3; do
  HEAD_REF="${branch}" bash -e -o pipefail -c "$(workflow_step "${protect}" "Validate source branch")"
done
for branch in feature/example ci/version-bump-invalid ci/version-bump-1.2.3-extra; do
  if HEAD_REF="${branch}" bash -e -o pipefail -c "$(workflow_step "${protect}" "Validate source branch")"; then
    echo "ERROR: invalid source branch was accepted: ${branch}" >&2
    exit 1
  fi
done
if HEAD_REF=develop HEAD_REPOSITORY=fork/DepAC bash -e -o pipefail -c "$(workflow_step "${protect}" "Validate source branch")"; then
  echo "ERROR: fork source was accepted" >&2
  exit 1
fi

GH_RESPONSE=$'VERSION\nsrc/m_version.f90\nCITATION.cff\nREADME.md' \
  bash -e -o pipefail -c "$(workflow_step "${protect}" "Validate bump PR files")"
if GH_RESPONSE=$'VERSION\nsrc/depac.f90' \
  bash -e -o pipefail -c "$(workflow_step "${protect}" "Validate bump PR files")"; then
  echo "ERROR: non-metadata change was accepted in a bump PR" >&2
  exit 1
fi

for branch in develop ci/version-bump-1.2.3; do
  export GH_RESPONSE
  GH_RESPONSE="$(jq -nc --arg branch "${branch}" '[
    {merged_at: "2026-12-01", merge_commit_sha: "merged-sha",
      base: {ref: "main"}, head: {ref: $branch, repo: {full_name: "example/DepAC"}}}
  ]')"
  : > "${GITHUB_OUTPUT}"
  bash -e -o pipefail -c "$(workflow_step "${ci}" "Identify the merged PR")"
  grep -Fxq "source=${branch}" "${GITHUB_OUTPUT}"
done
for response in '[]' \
  '[{"merged_at":null,"merge_commit_sha":"merged-sha","base":{"ref":"main"},"head":{"ref":"develop","repo":{"full_name":"example/DepAC"}}}]' \
  '[{"merged_at":"2026-12-01","merge_commit_sha":"old-sha","base":{"ref":"main"},"head":{"ref":"develop","repo":{"full_name":"example/DepAC"}}}]'; do
  : > "${GITHUB_OUTPUT}"
  GH_RESPONSE="${response}" bash -e -o pipefail -c "$(workflow_step "${ci}" "Identify the merged PR")"
  grep -Fxq "source=" "${GITHUB_OUTPUT}"
done

for increment in patch minor major; do
  fixture="${temp}/${increment}"
  mkdir -p "${fixture}/src"
  cp "${repo}/src/m_version.f90" "${fixture}/src/"
  cp "${repo}/CITATION.cff" "${fixture}/"
  cp "${repo}/README.md" "${fixture}/"
  printf '1.2.3\n' > "${fixture}/VERSION"
  git -C "${fixture}" init -q
  git -C "${fixture}" config user.name "Release test"
  git -C "${fixture}" config user.email "release-test@example.invalid"
  git -C "${fixture}" add .
  git -C "${fixture}" commit -qm "Merge develop [${increment}]"
  (
    cd "${fixture}"
    bash "${repo}/scripts/bump_version.sh"
    case "${increment}" in
      patch) expected=1.2.4 ;;
      minor) expected=1.3.0 ;;
      major) expected=2.0.0 ;;
    esac
    grep -Fxq "${expected}" VERSION
    grep -Fq "parameter :: VERSION = \"${expected}\"" src/m_version.f90
    grep -Fxq "version: ${expected}" CITATION.cff
    grep -Fxq "date-released: $(date -u +%Y-%m-%d)" CITATION.cff
    mkdir coverage_html
    printf 'LF:4\nLH:3\n' > coverage_html/coverage.info
    COVERAGE_ENV_FILE=coverage.env bash "${repo}/scripts/update_coverage_badge.sh"
    grep -Fq 'coverage-75.00%25-orange' README.md
    today="$(date -u +%Y-%m-%d)"
    grep -Fq "release-${today//-/--}-blue" README.md
    printf 'invalid\n' > VERSION
    if bash "${repo}/scripts/bump_version.sh"; then
      echo "ERROR: invalid version was accepted" >&2
      exit 1
    fi
  )
done

git init -q --bare "${temp}/remote.git"
git clone -q "${temp}/remote.git" "${temp}/sync"
(
  cd "${temp}/sync"
  git config user.name "Release test"
  git config user.email "release-test@example.invalid"
  git switch -qc main
  printf '1.2.3\n' > VERSION
  git add VERSION
  git commit -qm initial
  git branch develop
  git push -q origin main develop
  printf '1.2.4\n' > VERSION
  git add VERSION
  git commit -qm bump
  git push -q origin main
  : > "${GITHUB_OUTPUT}"
  bash -e -o pipefail -c "$(workflow_step "${ci}" "Check whether develop already contains main")"
  grep -Fxq 'done=false' "${GITHUB_OUTPUT}"
  test "$(git rev-parse origin/main)" != "$(git rev-parse origin/develop)"

  release_guard="$(workflow_step "${ci}" "Decide whether to release" | sed \
    -e 's/${{ steps.release.outputs.version }}/1.2.4/g')"
  : > "${GITHUB_OUTPUT}"
  BEFORE_SHA=HEAD^ bash -e -o pipefail -c "${release_guard}"
  grep -Fxq 'should_release=true' "${GITHUB_OUTPUT}"
  grep -Fxq 'version_changed=true' "${GITHUB_OUTPUT}"
  git tag 1.2.4
  git push -q origin refs/tags/1.2.4
  : > "${GITHUB_OUTPUT}"
  BEFORE_SHA=HEAD^ bash -e -o pipefail -c "${release_guard}"
  grep -Fxq 'should_release=false' "${GITHUB_OUTPUT}"
  grep -Fxq 'version_changed=true' "${GITHUB_OUTPUT}"
  if BEFORE_SHA=missing-commit bash -e -o pipefail -c "${release_guard}"; then
    echo "ERROR: failed release comparison was treated as success" >&2
    exit 1
  fi

  git switch -q develop
  git merge -q --no-ff origin/main -m "synchronize release"
  git push -q origin develop
  : > "${GITHUB_OUTPUT}"
  bash -e -o pipefail -c "$(workflow_step "${ci}" "Check whether develop already contains main")"
  grep -Fxq 'done=true' "${GITHUB_OUTPUT}"
  test "$(git rev-parse origin/main)" != "$(git rev-parse origin/develop)"
  git diff --exit-code origin/main origin/develop
  printf 'preserve new develop work\n' > develop-only
  git add develop-only
  git commit -qm "new development"
  git push -q origin develop
  git switch -q main
  git commit -qm "another main commit" --allow-empty
  git push -q origin main
  git switch -q develop
  : > "${GITHUB_OUTPUT}"
  bash -e -o pipefail -c "$(workflow_step "${ci}" "Check whether develop already contains main")"
  grep -Fxq 'done=false' "${GITHUB_OUTPUT}"
  test "$(git rev-parse develop)" = "$(git rev-parse origin/develop)"

  git merge -q origin/main -m "sync release"
  git push -q origin develop
  : > "${GITHUB_OUTPUT}"
  bash -e -o pipefail -c "$(workflow_step "${ci}" "Check whether develop already contains main")"
  grep -Fxq 'done=true' "${GITHUB_OUTPUT}"
  grep -Fxq 'preserve new develop work' develop-only
)

echo "Release automation regression tests passed"
