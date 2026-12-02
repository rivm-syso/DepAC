[![CI DepAC](https://github.com/rivm-syso/DepAC/actions/workflows/ci_depac.yml/badge.svg)](https://github.com/rivm-syso/DepAC/actions/workflows/ci_depac.yml)
![Coverage](https://img.shields.io/badge/coverage-94.63%25-orange)
![GitHub Tag](https://img.shields.io/github/v/tag/rivm-syso/DepAC)
![Release Date](https://img.shields.io/badge/release-2026--12--01-blue)

# DepAC: Deposition of Airborne Compounds

DepAC (Deposition of Airborne Compounds) is a scientific Fortran library and toolkit for modeling atmospheric deposition processes. Developed by RIVM, DepAC provides robust routines for calculating dry deposition velocities, resistances, conductances, and compensation points for a specific set of chemical species and land use types.

## Features
- Modular Fortran codebase with strict input validation and error handling.
- Calculation of canopy, soil, and stomatal resistances.
- Support for compensation point logic and effective resistance computation
- Configurable logging and verbosity for scientific debugging.
- Designed for integration with other atmospheric and environmental models.
- Fully compatible with [fpm](https://github.com/fortran-lang/fpm) for easy building and testing

## Getting Started
DepAC is intended for use by atmospheric scientists, modelers, and developers working on air quality, deposition, and ecosystem impact studies. The code is organized into modules for configuration, input validation, calculation routines, and output management. See the documentation (`doc`) and example usage for details on integrating DepAC into your workflow.

### Installing DepAC

To use DepAC within a Conda environment, follow these steps:

1. **Create and activate the Conda environment:**
    ```bash
    conda env create -f depac.yml
    conda activate depac
    ```
2. **Install fortitude**
    ```bash
    pip install fortitude-lint
    ```

2. **Verify the installation:**
    ```bash
    fpm test
    ```

4. **Build the application:**
    ```bash
    fpm build --profile release
    ```


# Code Coverage

Unit-tests currently at 100% code coverage for the calculation modules
with 100% of the subroutines tested.

Verify using:
```bash
fpm test --profile debug --flag --coverage
mkdir -p coverage_html && (   cd coverage_html &&   gcov ../build/gfortran_*/DepAC/src*.gcda -r ../src/ -b; )
geninfo ./build/gfortran_*/DepAC/src*.gcda -b . -o ./coverage_html/coverage.info
genhtml ./coverage_html/coverage.info -o ./coverage_html/temp
```

A coverage report will be generated in the `coverage_html` folder. Open `coverage_html/temp/index.html` in a web browser to view the detailed coverage report.

> **Note:**  
> It is wise to use the following pre-push hook to check if your push will pass code checks. Add to the `.git/hooks` folder. (filename: `pre-push`) 
>
> ```bash
> #!/bin/bash
>
> echo "Running fpm test..."
> fpm test
> FPM_STATUS=$?
>
> echo "Running fortitude check..."
> fortitude check
> FORTITUDE_STATUS=$?
>
> if [ $FPM_STATUS -ne 0 ] || [ $FORTITUDE_STATUS -ne 0 ]; then
>   echo "Pre-push hook failed: tests or style check did not pass."
>   exit 1
> fi
> ```

## Automated releases

Merging a pull request from `develop` into `main` starts the release flow after
lint, build, tests, and coverage pass:

1. CI creates a `ci/version-bump-MAJOR.MINOR.PATCH` PR into `main` and enables
   auto-merge. It updates `VERSION`, `src/m_version.f90`, `CITATION.cff`, and the
   README coverage/release-date badges. `fpm.toml` already reads `VERSION`.
2. Once the bump PR merges and main's checks pass, CI creates the version tag
   and GitHub release. Bump PR merges do not trigger another bump.
3. CI fast-forwards `develop` to `main` when possible, making them identical.
   If new work has diverged on `develop`, CI instead opens an auto-merging
   `main` into `develop` PR, preserving that work. Conflicts require resolution.

The default increment is a patch. Include `[minor]` or `[major]` in the merge
commit message (or squash-merge message) to request a larger increment.
Manual CI runs only validate the code; they do not create releases.

Repository setup (Settings):

- Enable **Allow auto-merge** and **Allow merge commits**.
- Add an Actions secret named `RELEASE_TOKEN`: a fine-grained PAT with access
  to this repository and **Contents: read/write** and **Pull requests:
  read/write**. Use an automation account with write access. Unlike the
  default `GITHUB_TOKEN`, this token triggers CI on the generated PRs/pushes.
- Keep the required CI and `allow-only-develop` checks on `main`. That check
  allows same-repository `develop` PRs and version-bump PRs restricted to the
  release metadata files.
- Permit the automation account to fast-forward `develop` (including a
  bypass of a PR-only rule if applicable). Do not bypass required checks on
  `main`. Required human approvals still require a reviewer; remove that
  requirement for bump PRs if fully unattended merging is needed.

Validate changes to release automation locally with
`bash scripts/test_release_automation.sh` and `actionlint`.

# Version History
- 5.0.4 Added small improvements to align exactly with old DepAC from ops_lt
- 5.0.3 Important bug fix where a table was transposed accidentally
- 5.0.2 Minor bug fixes, fixed gfortran version and added DOI number to citation information. (release date: 2026-08-17)
- 5.0.0 Major refactor and restructuring of the codebase to improve modularity and maintainability. This version includes significant changes to the internal architecture and may require updates to existing code that depends on DepAC.  It specifically adds more extensive possibilities for the use of other parameterisations.in a run. (release date: 2026-05-12)
- 4.0.0 First version on GitHub with a complete rewrite of the codebase to improve modularity, maintainability, and performance. This version includes significant changes to the internal architecture and may require updates to existing code that depends on DepAC. Also added EUPL 1.2 Licence (release date: 2026-03-11)
- 1.4.0 First releasable version of DepAC with 100% code coverage and working CI/CD implementation. This version is compatible with the new DepAC module in OPS_LT. (release date: 2026-03-11)
- 1.3.2 Significant performace improvements by using indices comparisons instead of string comparisons in determining component types and land use types.
- 1.3.1 Added better documentation and comments to the code with publications where missing.
- 1.3.0 The newest version which is working with OPS_LT for the implementation of the new DepAC module in OPS_LT.
- 1.2.0 Added ra and rb calculation functions to the public interface of depac_calc module. Also added separate DepAC calculation functions for partial and finishing calculations.
- 0.5.0 First version with working CI/CD implementation, documentation, code review and unit-testing with 92% path coverage and 100% of subroutines tested.
- 0.0.2 Initial release of the new DepAC module.
