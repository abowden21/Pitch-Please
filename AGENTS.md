# Pitch Please — development policy

- Work autonomously and proceed through the approved V1 plan.
- Do not ask for input on routine implementation, art, or refactoring decisions.
- Ask only when blocked by authentication, destructive operations, or a major scope decision.
- Keep V1 focused on one polished campsite, one physical tent, and Steam co-op.
- Do not add a unit-test framework or spend time writing routine unit tests.
- Prefer short live playtests, runtime inspection, and targeted diagnostics.
- Do not implement proximity voice in V1.
- Preserve clean voice-service and Steam identity boundaries for V2.
- Use the strongest reasoning for tent physics and multiplayer synchronization.
- Use the 3D artist specialist for important art assets.
- Use cheaper utility agents and scripts for repetitive boilerplate.
- Commit and push working milestones without waiting for individual approval.

## Model and delegation strategy

- Astra: complex tent physics, multiplayer synchronization, architecture, integration, and final review. Use strong reasoning for risky changes.
- Sol: routine feature implementation, debugging, and general development.
- Luna: bounded repetitive scripts, boilerplate, documentation, and asset organization. Prefer deterministic scripts for repeated operations.
- Terra: visual inspection, screenshot review, and HUD readability when available.
- Use the 3D artist specialist for important Blender assets and maintain a consistent visual direction. Use original generated artwork for menu art where appropriate.
- Delegate only independent tasks with clear deliverables. Avoid permanently running agents or delegating small tasks whose coordination costs exceed the benefit.
- Keep visual quality and working gameplay central. Review integrated assets in Godot and use short live playtests to verify changes.
- Use available model names and capabilities as applicable. If a named model or specialist is unavailable, use the closest available capability and continue.
