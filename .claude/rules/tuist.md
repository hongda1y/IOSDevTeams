---
paths:
  - "Project.swift"
  - "Workspace.swift"
  - "Tuist.swift"
  - "Tuist/**"
---
# Tuist (only when CLAUDE.md "Project generator" is Tuist)

- The manifests (`Tuist.swift`, `Project.swift`, `Workspace.swift`, `Tuist/`) define the project.
  The generated `*.xcodeproj` / `*.xcworkspace` are git-ignored and never edited by hand.
- After adding or removing files, or after a manifest change: `tuist generate --no-open`. Any
  role may run it (it only rewrites generated files); only the main session edits manifests.
  After changing `Tuist/Package.swift`: `tuist install`, then generate.
- Build and test commands take `-workspace <AppName>.xcworkspace`. The build gate generates
  before each check.
- New targets (feature modules, test targets, extensions) are added in `Project.swift` by the
  main session — not with Xcode's File → New → Target.
- `.gitignore` must list `*.xcodeproj`, `*.xcworkspace` and `Derived/`.
