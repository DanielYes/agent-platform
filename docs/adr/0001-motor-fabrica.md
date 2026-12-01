# ADR-0001: Claude Agent SDK (Python) como motor de la fábrica de agentes

- **Estado:** Propuesto
- **Fecha:** 2026-12-01
- **Alcance:** cómo se ejecutan los agentes cuando la fábrica deja de ser solo una vista.
  No cubre el diseño de la web, la bandeja ni el modelo de datos de los encargos.

## Contexto

Hoy la fábrica (`fabrica/`) es una **vista pasiva**. `fabrica/servidor.py`, escrito solo con
la librería estándar de Python, recibe eventos del hook del plugin (`hooks/reportar_fabrica.py`:
inicio y fin de cada subagente, más una descripción corta), los guarda en SQLite, consulta
issues, PRs y runs con `gh` y los muestra en una planta 3D. Los agentes corren en las
máquinas de cada persona, dentro de sus sesiones de Claude Code; la fábrica solo los observa.

La hoja de ruta F0-F5 (dic 2026 a may 2027) busca que la fábrica sea **el lugar donde corren
los agentes**:

- Encargos que se crean desde la web.
- Una bandeja con aprobaciones, preguntas del agente y entregables.
- Más adelante, otras áreas además de desarrollo (piloto con contabilidad).

Restricciones del entorno:

- Servidor propio en la red local: Ubuntu 24.04, 8 núcleos, 8 GB de RAM y unos 6 GB libres
  de disco.
- Sin AWS CLI ni credenciales de AWS en el servidor.
- Credenciales de GitHub: un token fine-grained por dueño (usuario u organización) en
  `~/.config/fabrica/github-tokens`, sin sesión personal de `gh`. Los repos se clonan en el
  servidor con `fabrica/preparar_servidor.sh`.
- Los 16 subagentes del plugin `agent-platform` (`agents/`) ya definen roles, permisos y
  escalamiento. Reescribirlos para otro motor duplicaría la fuente de verdad.

Lo que el motor debe permitir, en orden de importancia:

1. **Control de permisos en vivo:** interceptar cada acción del agente para aprobarla,
   negarla o frenarla desde la bandeja.
2. **Streaming** de los mensajes del agente hacia la web mientras trabaja.
3. **Reutilizar los subagentes del plugin** sin copiarlos.
4. Bajo costo de mantenimiento para un equipo pequeño.
5. Que los repos y las credenciales sigan en el servidor propio.

## Decisión

El motor de la fábrica será el **Claude Agent SDK para Python**, corriendo como proceso en el
servidor de la red local, junto a (o integrado en) `fabrica/servidor.py`.

- Cada encargo abre una sesión del SDK con el directorio de trabajo en el repo clonado
  correspondiente.
- Los subagentes se cargan desde el plugin `agent-platform`; no se redefinen en código.
- Las decisiones de permiso pasan por el callback de permisos del SDK (`can_use_tool`) y los
  hooks, que la fábrica conecta con la bandeja de aprobaciones.
- Los mensajes que entrega la sesión se reenvían a la web.

El SDK es una **dependencia nueva**, aprobada por el responsable. `servidor.py` deja de ser
"solo stdlib" en la parte del motor; la vista pasiva puede seguir sin dependencias.

## Alternativas consideradas

### 1. `claude -p` como proceso por encargo

Lanzar la CLI en modo no interactivo por encargo y leer su salida
(`--output-format stream-json`).

- **A favor:** sin dependencia de Python nueva; reutiliza el plugin tal cual
  (`--agent agent-platform:<nombre>`); streaming de eventos por stdout.
- **En contra:** el control de permisos es estático (`--allowedTools`, modos de permiso) o
  requiere montar un servidor MCP de permisos aparte; aprobar o frenar una acción concreta
  desde la web queda como integración artesanal. Parsear la salida de un subproceso es más
  frágil que una API tipada.
- **Veredicto:** viable como respaldo, pero no cubre bien el requisito 1. El SDK expone el
  mismo motor con un callback de permisos nativo.

### 2. GitHub Actions disparando agentes

Ya existen workflows `on: workflow_call` con `anthropics/claude-code-action@v1`
(`on-issue-opened.yml`, `on-pr-opened.yml`, etc.).

- **A favor:** ya funciona; los runners son efímeros; reutiliza el plugin.
- **En contra:** no hay diálogo en vivo: un run no puede pausarse esperando una aprobación de
  la bandeja ni recibir respuestas a mitad de camino. El streaming hacia la web propia no es
  directo. Los repos y credenciales viven en GitHub, y cada área nueva (contabilidad) tendría
  que modelarse como repo y workflow. Minutos de Actions y latencia de arranque por encargo.
- **Veredicto:** se mantiene para lo que ya hace (reaccionar a eventos de GitHub), pero no
  sirve como motor de encargos interactivos.

### 3. API de Messages directa con bucle de herramientas propio

- **A favor:** control total; sin acoplarse al runtime de Claude Code.
- **En contra:** habría que construir y mantener lo que el SDK ya trae: herramientas de
  archivos y shell, gestión de contexto, subagentes, lectura del plugin, permisos. Los
  subagentes del plugin (Markdown con frontmatter para Claude Code) no se cargan solos.
- **Veredicto:** el costo de mantenimiento es el más alto, con poco beneficio para el caso.

### 4. Claude Managed Agents (agentes alojados por Anthropic)

- **A favor:** sin operar runtime propio; escalado y aislamiento a cargo de Anthropic.
- **En contra:** la ejecución ocurre fuera del servidor propio, así que los repos y los tokens
  de GitHub tendrían que estar accesibles desde la infraestructura de Anthropic, lo que
  contradice el requisito 5. *Supuesto, a verificar si se reconsidera:* no está confirmado en
  esta evaluación cómo se cargarían los subagentes del plugin ni qué granularidad de
  aprobación en vivo ofrece.
- **Veredicto:** descartada por ahora por dónde viven repos y credenciales; puede revisarse si
  el servidor local se queda corto.

## Consecuencias

**Autenticación y términos de uso** (resultado de F0-2, revisado el 2026-11-30 en la
documentación oficial):

- **Durante F0** solo una persona usa el SDK, con su propio plan de Claude. Está permitido:
  con el plan iniciado, el uso del SDK descuenta de los límites de esa suscripción.
- **Desde F1**, cuando otras personas manden encargos, hay que usar una **API key de una
  organización de Console con límite de gasto**. Los términos prohíben compartir la cuenta,
  operar en nombre de otros usuarios con credenciales de un plan y el acceso automatizado
  salvo con API key.
- Los planes Max, Ultra y Team incluyen créditos API mensuales que cubren el Agent SDK usado
  con API key; conviene evaluarlos antes de pagar consumo aparte.

**Operación y seguridad:**

- El servidor guardará una **credencial de Anthropic** (sesión del plan en F0, API key desde
  F1). Debe tratarse como los tokens de GitHub: fuera del repo, permisos 600 y rotación si
  se expone. Esto requiere revisión del agente `seguridad`.
- Con 8 GB de RAM y unos 6 GB libres de disco, el número de sesiones simultáneas es
  limitado. *Supuesto:* la cifra concreta no se conoce todavía y se mide en la prueba de
  concepto.
- La fábrica pasa de observar a ejecutar: un agente en el servidor puede escribir en los
  repos con los tokens fine-grained. Los permisos de esos tokens y la bandeja de
  aprobaciones pasan a ser la barrera principal.
- Los workflows de GitHub Actions existentes siguen vigentes; no se reemplazan.

**Validación pendiente:**

- **F0-4 (prueba de concepto)** valida esta decisión: abrir una sesión con un agente del
  plugin, transmitir sus mensajes en vivo (en la prueba, a la terminal; la web llega en F1) y
  frenar una acción con el callback de permisos. El script está en `fabrica/poc/`.
  Si alguno de los tres falla, este ADR se revisa antes de pasar a `Aceptado`.
- **F0-5** mide el consumo (tokens y costo por encargo) para dimensionar el límite de gasto
  de F1.

**Escalamiento:** la decisión tiene impacto en costos (consumo de API desde F1) y en
seguridad (credenciales en el servidor), por lo que requiere aprobación humana explícita.

## Fuentes

- Claude Code, aspectos legales y de cumplimiento:
  <https://code.claude.com/docs/en/legal-and-compliance>
- Claude Agent SDK, visión general: <https://code.claude.com/docs/en/agent-sdk/overview>
- Usar el Claude Agent SDK con tu plan de Claude:
  <https://support.claude.com/en/articles/15036540-use-the-claude-agent-sdk-with-your-claude-plan>
- Créditos API mensuales para los planes Max, Ultra y Team:
  <https://support.claude.com/en/articles/17154008-monthly-api-credits-for-max-ultra-and-team-plans>
