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

gh() { printf '%s\n' "${GH_RESPONSE}"; }
export -f gh
export GITHUB_REPOSITORY="example/DepAC" GITHUB_SHA="merged-sha"
export PR_NUMBER=1
export HEAD_REPOSITORY="${GITHUB_REPOSITORY}"
export GITHUB_OUTPUT="${temp}/output"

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
  bash -e -o pipefail -c "$(workflow_step "${ci}" "Fast-forward develop when possible")"
  grep -Fxq 'done=true' "${GITHUB_OUTPUT}"
  test "$(git rev-parse origin/main)" = "$(git rev-parse origin/develop)"

  release_guard="$(workflow_step "${ci}" "Decide whether to release" | sed \
    -e 's/${{ github.event.before }}/HEAD^/g' \
    -e 's/${{ github.sha }}/HEAD/g' \
    -e 's/${{ steps.release.outputs.version }}/1.2.4/g')"
  : > "${GITHUB_OUTPUT}"
  bash -e -o pipefail -c "${release_guard}"
  grep -Fxq 'should_release=true' "${GITHUB_OUTPUT}"
  grep -Fxq 'version_changed=true' "${GITHUB_OUTPUT}"
  git tag 1.2.4
  git push -q origin refs/tags/1.2.4
  : > "${GITHUB_OUTPUT}"
  bash -e -o pipefail -c "${release_guard}"
  grep -Fxq 'should_release=false' "${GITHUB_OUTPUT}"
  grep -Fxq 'version_changed=true' "${GITHUB_OUTPUT}"

  git switch -q develop
  git merge -q --ff-only origin/develop
  git commit -qm "new development" --allow-empty
  git push -q origin develop
  git switch -q main
  git commit -qm "another main commit" --allow-empty
  git push -q origin main
  git switch -q develop
  : > "${GITHUB_OUTPUT}"
  bash -e -o pipefail -c "$(workflow_step "${ci}" "Fast-forward develop when possible")"
  grep -Fxq 'done=false' "${GITHUB_OUTPUT}"
  test "$(git rev-parse develop)" = "$(git rev-parse origin/develop)"

  git merge -q origin/main -m "sync release"
  git push -q origin develop
  : > "${GITHUB_OUTPUT}"
  bash -e -o pipefail -c "$(workflow_step "${ci}" "Fast-forward develop when possible")"
  grep -Fxq 'done=true' "${GITHUB_OUTPUT}"
)

echo "Release automation regression tests passed"
