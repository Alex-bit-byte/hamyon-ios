
# iOS Development Rules

## Technology
- Use Swift and SwiftUI.
- Prefer native Apple frameworks.
- Use SwiftData for local persistence when appropriate.
- Use async/await for asynchronous operations.
- Use UIKit only when SwiftUI cannot reasonably meet the requirement.

## Swift
- Use modern Swift features.
- Use async/await for asynchronous operations.
- Handle errors explicitly.
- Avoid force unwraps unless demonstrably safe.
- Follow Swift naming conventions.
## SwiftUI
- Prefer native SwiftUI components.
- Follow Apple's Human Interface Guidelines.
- Support dark mode and Dynamic Type.
- Implement loading, empty, and error states.
- Ensure accessibility.

## Data
- Prefer SwiftData for suitable local persistence.
- Never store passwords or API secrets in source code.
- Validate user input.

## Testing
- Build the project after significant changes.
- Write tests for important business logic.
- Fix compiler errors before completing a task.
- Never claim a build or test succeeded without running it.

## Architecture
- Keep views small and focused.
- Separate business logic from UI.
- Use reusable components.
- Avoid unnecessary dependencies.
- Follow a consistent project structure.

## UI/UX
- Follow Apple's Human Interface Guidelines.
- Support light and dark appearance.
- Use SF Symbols where appropriate.
- Handle loading, empty, error, and success states.
- Support Dynamic Type and accessibility.

## Quality
- Build the project after meaningful changes.
- Add tests for important business logic.
- Fix compiler errors before considering a task complete.
- Do not claim tests passed unless they were actually run.
- Review changes before modifying unrelated files.

## Security
- Never hardcode API keys or passwords.
- Never commit secrets to Git.
- Validate input and handle errors safely.

## Workflow
1. Inspect the existing project before making changes.
2. Explain the implementation plan for major features.
3. Implement one coherent feature at a time.
4. Build and test whenever the environment allows it.
5. Summarize changes and report any unresolved issues.
