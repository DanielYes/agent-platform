# Prueba de concepto del motor (F0-4)

Valida el ADR-0001: un encargo ejecutado con el Claude Agent SDK, usando un agente del
plugin, con los mensajes transmitidos en vivo y las acciones pasando por un callback de
permisos. No es código de producción: la fábrica lo reemplazará en F1.

## Instalar (en el servidor)

```bash
cd ~/proyectos/agent-platform/fabrica/poc
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
.venv/bin/python -c "import claude_agent_sdk"   # comprueba la instalación
```

El SDK trae su propia copia de Claude Code. Durante F0 se autentica con **tu** plan de
Claude (ver ADR-0001). Abre esa copia una vez y elige iniciar sesión con tu cuenta de
Claude; las credenciales quedan en `~/.claude/` y el SDK las usa. Luego sal con `/exit`:

```bash
$(find .venv -path '*_bundled/claude' -type f)
```

No definas `ANTHROPIC_API_KEY`: si existe, el uso se cobra como API.

## Ejecutar

```bash
.venv/bin/python encargo.py --repo ~/proyectos/agent-platform --agente revisor \
  "Revisa el último commit de main y resume los riesgos"
```

- `Read`, `Grep` y `Glob` se aprueban solos.
- `git push`, `gh pr merge/close`, `rm -rf`, `sudo` y `curl | sh` se frenan sin preguntar.
- Cualquier otra acción (Bash, Write, Edit…) se te pregunta en la terminal: `s` aprueba.

## Criterio de salida de F0-4

1. La sesión carga el agente del plugin (se nota en su forma de responder y en las
   herramientas que usa).
2. Los mensajes aparecen mientras el agente trabaja, no solo al final.
3. Al menos una acción se frena con el callback y el agente sigue sin ejecutarla.

Cada ejecución agrega una línea a `mediciones.jsonl` (ignorado por git) con duración,
turnos, tokens y costo estimado. Úsalo para F0-5.
