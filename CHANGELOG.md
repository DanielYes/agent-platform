# Changelog

Todos los cambios relevantes de este proyecto se documentan aquí.
El formato sigue [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y el proyecto usa [SemVer](https://semver.org/lang/es/).

## [Unreleased]

### Added

- Fábrica de agentes (`fabrica/`): servidor local sin dependencias y página 3D en vivo con agentes activos por máquina y proyecto, issues, PRs y runs de GitHub.
- `fabrica/preparar_servidor.sh`: verifica el equipo servidor (hardware, Python, git y gh), configura un token fine-grained de GitHub por dueño y clona los repos de una lista privada.
- Hook del plugin (`hooks/`) que reporta a la fábrica el inicio y fin de cada agente con una descripción corta. Inactivo si `FABRICA_URL` no está definida.
- Bloque `git` en `agents.yaml` (`rama_integracion`, `rama_produccion`). Los agentes que crean ramas eligen la base y el destino del PR según la solicitud y preguntan cuando no está claro.
- Agente `servidores`: diagnóstico de servidores Linux por SSH con alias de `~/.ssh/config` y `ssh-agent`; solo lectura salvo confirmación explícita.
- Agentes `desarrollador-frontend` y `github` (estado de repos, ramas, commits y PRs con orden explícita).
- `tech-lead` funciona también como líder de sesión (`claude --agent agent-platform:tech-lead`): planea, delega, exige el contrato de API y consolida.
- `producto` redacta historias de usuario y genera el entregable con la plantilla del proyecto (p. ej. PDF).
- Soporte para workspaces con varios repositorios.
- `onboarding` detecta el modelo de ramas del repositorio y `revisor` señala PRs con una rama destino incorrecta.

### Changed

- `documentacion` produce documentos formales con la plantilla, la estructura y el estilo que defina el proyecto en la sección "Documentación" de `AGENTS.md` o `CLAUDE.md`, y pasa a usar el modelo `sonnet`. La plantilla `AGENTS.md.template` incluye esa sección.
- **Incompatible:** `desarrollador-python` pasa a llamarse `desarrollador-backend` y admite Python o Node. Actualiza `agents.yaml` y cualquier invocación por nombre.
- `qa` usa el framework de pruebas del proyecto en vez de asumir pytest, y no introduce uno nuevo sin aprobación.
- Los agentes aceptan `CLAUDE.md` como alternativa a `AGENTS.md`.
- `tech-lead` usa el modelo `opus`.
- `on-merge-main` abre el PR de documentación hacia la rama que recibió el merge, no siempre hacia `main`.
- README: columna "Para qué sirve" en la tabla de agentes.

### Fixed

- `onboarding` tiene dos modos. **Inicial** (por defecto): genera solo lo que falta y propone en el PR lo que les falte a `AGENTS.md`, `CLAUDE.md` y `agents.yaml` existentes. **Actualización** (a pedido): edita esos archivos con cambios puntuales, sin reescribirlos ni cambiar decisiones humanas. En sesión interactiva muestra el plan antes de crear ramas.

## [0.1.0] - 2026-11-24

### Added

- Manifiestos de plugin y marketplace de Claude Code (`.claude-plugin/`).
- 13 subagentes agrupados por fase: `tech-lead`, `onboarding`, `producto`, `arquitecto`, `desarrollador-python`, `infraestructura`, `cicd`, `qa`, `revisor`, `seguridad`, `observabilidad`, `costos` y `documentacion`.
- Workflows reutilizables: `ci-python`, `security-scan` y `deploy-aws`.
- Workflows de agentes: `on-issue-opened`, `on-pr-opened`, `on-pr-infra`, `on-merge-main` y `scheduled-weekly`.
- Stack de CDK en Python con el proveedor OIDC de GitHub y los roles `infra-readonly`, `cicd-deployer`, `observabilidad-logs`, `costos-billing` y `seguridad-audit`.
- Plantillas `AGENTS.md.template` y `agents.yaml.template`.

[Unreleased]: https://github.com/DanielYes/agent-platform/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/DanielYes/agent-platform/releases/tag/v0.1.0
