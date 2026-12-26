# H Memo Windows 코드 서명 적용 계획

- 작성일: 2026-08-28
- 상태: 승인됨 · 구현 중
- 목표: H Memo의 Windows MSI/NSIS 설치 파일을 릴리스 시 Azure Artifact Signing으로 서명하여, 파일 변조·배포자 확인과 Windows 설치 신뢰도를 높입니다.

## 1. 적용 범위와 완료 조건

1. `v*` 태그 또는 `release_tag`가 지정된 수동 릴리스에서만 서명된 Windows 설치 파일을 만듭니다.
2. 일반 Pull Request 빌드는 기존처럼 테스트·검증용 unsigned 아티팩트를 만들 수 있지만, GitHub Release에는 업로드하지 않습니다.
3. 서명 비밀값이나 개인 키는 저장소, 로그, 아티팩트에 기록하지 않습니다.
4. 릴리스 빌드는 서명 설정이 없거나 서명 결과가 유효하지 않으면 성공하지 않도록 fail-closed로 동작합니다.
5. Windows 릴리스 검증 단계에서 생성된 모든 최상위 `*.msi` 및 `*.exe`의 Authenticode 상태가 `Valid`인지 확인합니다.

## 2. 선택한 서명 방식

Azure Artifact Signing 공식 GitHub Action과 GitHub OIDC를 사용합니다. 승인 후 Tauri 공식 가이드와 Microsoft 공식 Action 문서를 추가 대조하여, 장기 보관되는 Azure client secret을 사용하는 custom CLI보다 OIDC 방식이 안전하다고 판단해 인증 경로를 보강했습니다.

- 인증서 개인 키를 GitHub Actions에 PFX로 보관하지 않습니다.
- Azure App Registration의 client secret도 저장하지 않습니다.
- GitHub Actions가 발급한 단기 OIDC 토큰으로 Azure에 로그인합니다.
- `windows-release` 보호 환경으로 서명 job을 제한하고 OIDC subject를 저장소와 환경에 고정합니다.
- 서명 서비스의 계정·프로필·엔드포인트는 GitHub Actions Variables로 주입합니다.
- Tauri가 먼저 앱 바이너리를 만들고, Artifact Signing Action이 앱 바이너리와 최종 MSI/NSIS 설치 파일을 서명합니다.
- 기본 `tauri.conf.json`은 수정하지 않아 일반 개발·PR 빌드가 Azure 자격 증명을 요구하지 않도록 합니다.

필요한 GitHub 설정 이름은 다음과 같이 고정합니다. 서명 job은 `windows-release` environment를 사용합니다.

- Variables: `WINDOWS_ARTIFACT_SIGNING_ENDPOINT`, `WINDOWS_ARTIFACT_SIGNING_ACCOUNT`, `WINDOWS_ARTIFACT_SIGNING_PROFILE`
- Secrets: `AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`

Azure Artifact Signing 계정, Certificate Profile, App Registration 및 필요한 권한은 저장소 밖에서 한 번 생성해야 합니다. 해당 값이 없는 상태에서 실제 서명을 완료했다고 보고하지 않습니다.

## 3. 변경 대상

### `.github/workflows/windows-tauri.yml`

- 릴리스 빌드에서만 `azure/login@v3`와 `azure/artifact-signing-action@v2`를 실행합니다.
- GitHub OIDC 권한을 릴리스 Windows job에만 부여합니다.
- Azure Variables/Secrets를 서명 단계에만 전달합니다.
- 앱 바이너리를 먼저 `--no-bundle`로 만들고 서명한 뒤 MSI/NSIS 번들을 생성합니다.
- 최종 `*.msi` 및 `*.exe` 설치 파일을 다시 서명합니다.
- 릴리스 후 `Get-AuthenticodeSignature`로 MSI/NSIS 결과를 검증합니다.
- 서명 검증 실패 시 GitHub Release 업로드 단계에 도달하지 않도록 순서를 유지합니다.

### `scripts/windows-workflow.test.ts`

- signing config 사용 조건, CLI 설치, 필수 환경 변수 이름, 서명 검증 단계, Release 업로드 전 검증을 회귀 테스트합니다.
- 비릴리스 PR 빌드가 서명 비밀값을 요구하지 않는다는 조건도 고정합니다.

### `docs/release.md` 및 `docs/build-windows.md`

- Azure 리소스 준비, GitHub Variables/Secrets 등록 위치, 릴리스 실행 순서, 서명 검증 결과 해석을 한국어로 기록합니다.
- 개인 키·실제 비밀값은 문서에 기록하지 않습니다.
- 현재 unsigned 상태 안내를 실제 signing pipeline 준비 상태와 정확히 일치하도록 갱신합니다.

## 4. 검증 순서

1. 계획 승인 후 변경 파일을 작성합니다.
2. `npm test -- scripts/windows-workflow.test.ts`로 워크플로 계약을 먼저 확인합니다.
3. `npm run check:versions`와 `npm run typecheck`를 실행합니다.
4. `npm run build` 및 `git diff --check`를 실행합니다.
5. macOS에서는 Windows 서명 바이너리를 직접 만들 수 없으므로, GitHub Actions Windows job에서 릴리스 경로를 실행합니다.
6. Actions 결과에서 앱 바이너리와 각 MSI/EXE의 `Status: Valid`, 서명자, timestamp를 확인한 뒤에만 서명 완료로 보고합니다.

## 5. 범위 밖과 잔여 조건

- Microsoft Store 개발자 계정 등록 및 앱 심사 제출은 이번 변경에 포함하지 않습니다.
- Azure 구독·Artifact Signing 계정 생성과 GitHub 저장소 Variables/Secrets 입력은 사용자 계정 권한이 필요한 외부 설정입니다.
- 앱 화면, `업데이트 내역` UI, 키보드/모바일 동작은 변경하지 않으므로 `gi-pulse`, reduced-motion, VoiceOver 검증 변경도 없습니다.
- 코드 서명은 배포자·무결성 확인을 제공하지만 앱 내부의 OAuth/Firebase 설계 자체를 보안 심사하는 작업은 아닙니다.
