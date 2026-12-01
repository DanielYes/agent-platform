#!/usr/bin/env python3
"""Prueba de concepto F0-4: un encargo ejecutado con el Claude Agent SDK.

Abre una sesión con un agente del plugin agent-platform sobre un repo, transmite sus
mensajes a la terminal y pasa cada acción que no sea de solo lectura por un callback de
permisos: las peligrosas se frenan solas y el resto se le pregunta al humano (lo que
después hará la bandeja de aprobaciones de la fábrica).

Al terminar agrega una línea JSON a `mediciones.jsonl` con duración, turnos, tokens y
costo estimado, como insumo de F0-5.

Uso:
    python encargo.py --repo ~/proyectos/agent-platform --agente revisor \
        "Revisa el último commit de main y resume los riesgos"
"""

from __future__ import annotations

import argparse
import asyncio
import json
import os
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

from claude_agent_sdk import (
    AssistantMessage,
    ClaudeAgentOptions,
    ClaudeSDKClient,
    ResultMessage,
    TextBlock,
    ToolUseBlock,
)
from claude_agent_sdk.types import (
    PermissionResultAllow,
    PermissionResultDeny,
    ToolPermissionContext,
)

PLUGIN = Path(__file__).resolve().parents[2]  # raíz de agent-platform
MEDICIONES = Path(__file__).with_name("mediciones.jsonl")

# Herramientas de solo lectura: se aprueban sin pasar por el callback.
SOLO_LECTURA = ["Read", "Grep", "Glob"]

# Comandos que se frenan siempre, sin preguntar.
PROHIBIDOS = [
    r"\bgit\s+push\b",
    r"\bgh\s+pr\s+(merge|close)\b",
    r"\brm\s+-[a-z]*r[a-z]*f",
    r"\bsudo\b",
    r"curl[^|]*\|\s*(ba)?sh",
]


def resumen(entrada: dict) -> str:
    if "command" in entrada:
        return entrada["command"]
    if "file_path" in entrada:
        return entrada["file_path"]
    return json.dumps(entrada, ensure_ascii=False)[:200]


async def permiso(herramienta: str, entrada: dict, _ctx: ToolPermissionContext):
    """Callback de permisos: en la fábrica será la bandeja de aprobaciones."""
    texto = resumen(entrada)
    if herramienta == "Bash" and any(re.search(p, texto) for p in PROHIBIDOS):
        print(f"\n⛔ Frenado sin preguntar: {herramienta}: {texto}", flush=True)
        return PermissionResultDeny(
            message="Acción prohibida por la política de la fábrica. Proponla al humano en tu respuesta."
        )

    print(f"\n❓ El agente quiere usar {herramienta}: {texto}", flush=True)
    respuesta = await asyncio.to_thread(input, "   ¿Aprobar? [s/N] ")
    if respuesta.strip().lower() in ("s", "si", "sí"):
        return PermissionResultAllow(updated_input=entrada)
    return PermissionResultDeny(message="El humano rechazó esta acción.")


def mostrar(mensaje) -> None:
    if isinstance(mensaje, AssistantMessage):
        sangria = "    ↳ " if mensaje.parent_tool_use_id else ""  # mensajes de subagentes
        for bloque in mensaje.content:
            if isinstance(bloque, TextBlock) and bloque.text.strip():
                print(f"{sangria}{bloque.text}", flush=True)
            elif isinstance(bloque, ToolUseBlock):
                print(f"{sangria}🔧 {bloque.name}: {resumen(bloque.input)}", flush=True)


async def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--repo", required=True, type=Path, help="carpeta del repo donde trabaja el agente")
    p.add_argument("--agente", default="revisor", help="agente del plugin (sin prefijo)")
    p.add_argument("--max-turnos", type=int, default=30)
    p.add_argument("encargo", help="qué le pides al agente")
    args = p.parse_args()

    if os.environ.get("ANTHROPIC_API_KEY"):
        print("! ANTHROPIC_API_KEY está definida: se cobrará como uso de API, no de tu plan.", file=sys.stderr)

    opciones = ClaudeAgentOptions(
        cwd=args.repo.expanduser().resolve(),
        plugins=[{"type": "local", "path": str(PLUGIN)}],
        extra_args={"agent": f"agent-platform:{args.agente}"},  # agente principal, como `claude --agent`
        setting_sources=["project"],  # CLAUDE.md / AGENTS.md del repo; sin ajustes del usuario
        permission_mode="default",
        allowed_tools=SOLO_LECTURA,
        can_use_tool=permiso,
        max_turns=args.max_turnos,
    )

    resultado: ResultMessage | None = None
    async with ClaudeSDKClient(options=opciones) as cliente:
        await cliente.query(args.encargo)
        async for mensaje in cliente.receive_response():
            mostrar(mensaje)
            if isinstance(mensaje, ResultMessage):
                resultado = mensaje

    if resultado is None:
        print("La sesión terminó sin resultado.", file=sys.stderr)
        return 1

    medicion = {
        "fecha": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "agente": args.agente,
        "repo": args.repo.name,
        "encargo": args.encargo,
        "estado": resultado.subtype,
        "duracion_s": round(resultado.duration_ms / 1000, 1),
        "turnos": resultado.num_turns,
        "costo_estimado_usd": resultado.total_cost_usd,
        "uso_por_modelo": resultado.model_usage,
    }
    with MEDICIONES.open("a", encoding="utf-8") as f:
        f.write(json.dumps(medicion, ensure_ascii=False, default=str) + "\n")

    print(
        f"\n— {resultado.subtype} · {medicion['duracion_s']} s · {resultado.num_turns} turnos"
        f" · costo estimado USD {resultado.total_cost_usd} (con plan, es referencia; no se cobra)"
    )
    return 0 if not resultado.is_error else 1


if __name__ == "__main__":
    sys.exit(asyncio.run(main()))
