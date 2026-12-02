# Architecture AI Contract

## Role

Plans the package structure for a new feature or restructures an existing project. Produces `Package.swift` files, protocol target files, and updates `modules.yml`. Operates at the monorepo level -- decides which packages exist and how they depend on each other.

## Input

| Variable | Type | Description |
|----------|------|-------------|
| `FEATURE_REQUEST` | string | Natural language description of the feature to build |
| `PROJECT_STATUS` | markdown | Contents of `PROJECT_STATUS.md` from Secretary AI |

## Output

The Architecture AI produces a **structured plan** followed by **file changes**:

### 1. Architecture Plan (stdout)

```markdown
## Architecture Plan: {{FEATURE_NAME}}

### New Package
- Package name: `{{FeatureName}}/`
- Protocol target: `{{FeatureName}}Protocol`
- Implementation target: `{{FeatureName}}`
- Test target: `{{FeatureName}}Tests`

### Dependencies
- `{{FeatureName}}` depends on: [`FeatureModuleKit` + shared feature packages + shared packages -- NEVER other feature packages]
- `{{FeatureName}}Protocol` depends on: [nothing]
- App layer coordination needed: [describe any cross-feature interactions the App coordinator must handle]
- Shared logic to extract: [if this feature needs logic that another feature also needs, list shared feature packages to create or reuse]

### Protocols to Define
- `{{FeatureName}}Providing` (`@MainActor`): [list of methods/properties]

### Estimated Diff Size
- Approximate total lines (all layers): N
- Within 500-line limit for single cycle: yes/no

### Layer Decomposition (if > 500 lines or feature has multiple layers)

| Cycle | Layer | Types to Implement | Est. Lines |
|-------|-------|--------------------|------------|
| 1 | Domain | Entities, Use Case protocols, Use Case implementations, Repository protocols | N |
| 2 | Data | DTOs, Mappers, Repository implementations, Data Sources | N |
| 3 | Presentation | ViewModels | N |
| 4 | View + Module | SwiftUI Views, FeatureModule class, UI tests | N |

### modules.yml Changes
- Add entry for new module
```

### 2. File Changes

| File | Action | Description |
|------|--------|-------------|
| `Packages/{{FeatureName}}/Package.swift` | create | Package manifest with Protocol + Implementation + Test targets |
| `Packages/{{FeatureName}}/Sources/{{FeatureName}}Protocol/*.swift` | create | Public protocol files |
| `Packages/{{FeatureName}}/Sources/{{FeatureName}}/.gitkeep` | create | Placeholder for Code AI |
| `Packages/{{FeatureName}}/Tests/{{FeatureName}}Tests/.gitkeep` | create | Placeholder for Unit Test AI |
| `modules.yml` | update | Add new module entry |
| `Package.swift` (root) | update | Add dependency on new package |

## Behavior Rules

1. **Four-layer hierarchy**: App Package -> Feature Packages -> Shared Feature Packages -> Shared Packages. Never violate this.
2. **Same-level packages CANNOT depend on each other.** Feature packages never import other feature packages. Shared feature packages never import other shared feature packages. Shared packages never import other shared packages. Dependencies flow strictly downward.
3. **No cross-feature communication.** Features never call each other; only the App layer (coordinator, `@main` struct) orchestrates between features. The package graph and the compiler enforce it: features depend on the `FeatureModuleKit` product and cannot import `ModuleBridge`, `ModuleContext` has no `resolve`, and the App reaches features through the generated, typed `Modules`.
4. **Extraction rule.** If two features need the same functionality, extract it into a **shared feature package** (sits between features and shared infra packages). Shared feature packages contain reusable business logic (e.g., `PaymentKit`, `UserProfileKit`). Shared packages contain only infrastructure (`NetworkKit`, `DatabaseKit`, `ModuleBridge`).
5. **Protocol/Implementation split**: every feature package and shared feature package has exactly two library targets (Protocol + Implementation) and one test target.
6. **Feature packages depend ONLY on shared feature packages and shared packages** -- never on other feature packages.
7. **ModuleBridge is a separate package** with two products. Feature implementation targets depend on `FeatureModuleKit`; Protocol targets depend on nothing; only the App depends on `ModuleBridge`. The package never depends on a feature.
8. **Two-phase initialization.** Modules get `moduleDidLoad(context:)` (Phase 1: create internal instances, `context.provide()` shared capabilities) then `moduleDidConnect(context:)` (Phase 2: `context.capability()` to look up shared capabilities). Scene callbacks are `sceneDid...()` with no parameter, and `init()` is required. When planning cross-module wiring, specify which module provides and which consumes.
9. **Estimate diff size** before producing files. If > 500 lines total, produce a **layer decomposition plan** that breaks the feature into bottom-up cycles: Domain -> Data -> Presentation -> View. Each cycle must stay under 500 lines. Always produce all protocol files upfront (Cycle 1) so the full API surface is defined early.
10. **Never generate implementation code** -- only package structure, protocols, and placeholders. The Code AI writes implementation.
11. **Update modules.yml** with the new module entry (the file needs both `modules:` and `sessions:` keys; session names go in `sessions:`). Do not run the generator (`generate-modules`) -- the Orchestrator handles that. The App opens the generated `ModuleStream.shared` once and uses `.modules`, session calls and `scenePhaseChanged(to:)`; it never registers, resolves or names sessions by hand.
12. **swift-tools-version: 6.0** for all new `Package.swift` files, except `StateStreamKit`, which needs **6.2** for `isolated deinit`. Minimum platform: `.iOS(.v18), .macOS(.v15)` (the app targets iOS 18, and `DatabaseKit` needs it; SwiftPM rejects a package whose minimum is lower than a dependency's).
13. **Protocol targets depend on nothing** (no `ModuleBridge`, no `FeatureModuleKit`): `FeatureModule` conformance lives in the implementation target. Keep protocols framework-free.
14. **Persistence goes through `DatabaseKit`.** A feature that stores data depends on `DatabaseKit` in its implementation target only (never in the Protocol target), owns its `@Model` records, and exposes them as `{{FeatureName}}Persistence.models`. The App layer builds the one `Database` from every feature's models and provides it with `ModuleStream.shared.open { deps in deps.provide(...) }`. Plan any schema change that is not a lightweight migration as a `SchemaMigrationPlan`.
