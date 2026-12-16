# Fábrica de agentes

**Alcance:** cómo instalar y operar la vista en vivo de los agentes de `agent-platform`
en una red local: el servidor, la página 3D y la configuración de cada máquina.

**Fuera de alcance:** la definición de los agentes (`agents/`) y los workflows de CI.

## Cómo funciona

```
 Equipo A (hook) ──┐
                   ├──► servidor.py (equipo siempre encendido) ──► SQLite
 Equipo B (hook) ──┘       │  POST /eventos   (con token)
                           │  GET  /estado    (la página consulta cada 4 s)
                           │  GET  /          (página 3D)
                           └─ cada 2 min: `gh` → issues, PRs y runs de los repos con el topic
                                                     ▲
 Navegador en la red ─────────────────────────────────┘  http://<servidor>:8787
```

- **Hook** (`../hooks/`): viene con el plugin. Reporta cuándo un agente empieza
  (`SubagentStart`) y termina (`SubagentStop`), y la descripción corta de la tarea
  (`PreToolUse` de `Agent`, 3-5 palabras). **El encargo completo nunca sale de la
  máquina.** Si `FABRICA_URL` no está definida, no hace nada.
- **Servidor** (`servidor.py`): solo librería estándar de Python 3.10+, sin
  dependencias. Guarda las tareas en SQLite y borra el historial de más de 24 h.
- **Página** (`index.html`): three.js 0.170 desde jsDelivr (el navegador necesita internet).
  Cada agente es una máquina que se enciende cuando trabaja.

La página tiene dos vistas, que se alternan arriba a la derecha:

- **Planta:** una maqueta blanca donde las máquinas en verde están trabajando. EVI tiene una plaza propia y cada
  agente es una **máquina** según su rol: tanques de prueba (qa), bóveda con radar (seguridad),
  banda con prensa (cicd), grúa (infraestructura), racks (servidores), imprenta (documentación),
  entre otras. Un agente nuevo sin máquina propia recibe una turbina genérica; para darle una,
  agrega su función en `MAQUINAS`.
  - **Apagada:** blanca y quieta. **Trabajando:** verde y en movimiento. Al terminar da un
    destello; si la tarea se pierde o el encargo falla, parpadea en rojo. Al empezar una tarea, una
    luz verde viaja desde EVI hasta la máquina.
  - **Jerarquía:** se lee por tono, no por color: la plataforma es el área, las losas más claras son
    sus zonas y cada agente tiene una base con borde verde. Los nombres de áreas y zonas van en el
    borde más cercano a quien mira.
  - **Nombre del agente:** aparece al pasar el puntero, al elegirlo o mientras trabaja.
  - **Moverse:** arrastrar desplaza, la rueda acerca y el clic derecho (o `Q` y `E`) gira los 360°.
  - **Enfocar:** un clic en la máquina, en su nombre, en la lista o en el minimapa acerca la cámara
    y abre su ficha. Con una máquina enfocada, arrastrar gira alrededor de ella. `←` y `→` pasan de
    un agente a otro, primero los que trabajan; `Esc` vuelve a la vista general.
  - **Seguir la actividad:** la cámara va sola a la máquina que se enciende.
  - La **pantalla gigante** muestra los datos de `/estado`. Un área sin agentes se dibuja con
    edificios apagados.
- **Modo claro u oscuro** (botón ☀/☾, se guarda en el navegador; `?tema=claro` lo fuerza).
  three.js 0.170 llega desde jsDelivr.
- **Mapa** (`?vista=mapa`): un mapa conceptual por columnas: quién encarga, cada zona y los
  repos. Muestra el estado de cada agente y sus conexiones. Las conexiones fijas salen de los
  agentes que nombra la definición de cada uno; las animadas son encargos en curso. Al pasar el
  puntero sobre un agente se iluminan sus conexiones.

Las áreas se definen en `areas.json`: nombre, carpeta de agentes y nombre de cada zona. Un área
sin `agentes` se dibuja con edificios apagados. El servidor arma el catálogo (`GET /catalogo`)
desde ese archivo y desde la cabecera de cada agente.

Los encargos no se crean aquí: llegan desde el chat de EVI. Si la página llega por la puerta
de EVI, el seguimiento muestra el último encargo del motor.

Una tarea sin evento de fin durante 30 minutos (sesión cerrada, equipo apagado) pasa a
`perdida` y sale de la planta.

## 0. Preparar el equipo servidor

`preparar_servidor.sh` revisa el hardware, verifica Python 3.10+, git y gh, y comprueba que
cada token de GitHub tenga acceso a los repos de su dueño. Luego clona los repos de una
lista. No instala AWS CLI: el servidor no guarda credenciales de AWS. Puedes ejecutarlo
varias veces sin problema, porque los repos que ya existen solo se actualizan.

Las credenciales son un token fine-grained por dueño (usuario u organización), no una
sesión de `gh` con tu cuenta personal, que daría acceso a todas tus organizaciones. Van en
`~/.config/fabrica/github-tokens` con permisos 600, una línea `<owner> <token>` por dueño.
Si la organización exige aprobar los tokens, el script falla en ese dueño hasta que un
owner lo apruebe.

```bash
./preparar_servidor.sh ~/fabrica-repos.txt         # solo verifica y clona
./preparar_servidor.sh --instalar ~/fabrica-repos.txt   # además instala lo que falte (apt)
```

La lista va **fuera de este repositorio** porque nombra proyectos concretos. Lleva una
línea por repo con el formato `<carpeta-relativa> <owner/repo>`. Por defecto los repos se
clonan en `~/proyectos`; el segundo argumento cambia el destino.

## 1. Instalar el servidor

En el equipo que queda siempre encendido, con Python 3.10+ y `gh` autenticado
(`gh auth status`). `gh` es lo que permite ver repos privados: el servidor ve lo mismo
que esa cuenta.

```bash
git clone https://github.com/DanielYes/agent-platform.git
cd agent-platform/fabrica
python3 -c "import secrets; print(secrets.token_urlsafe(24))"   # guarda este token
FABRICA_TOKEN=<token> python3 servidor.py
```

Abre `http://<ip-del-servidor>:8787` desde otro equipo. Si no carga, abre el puerto
8787 en el firewall de ese equipo **solo para la red local**.

### Dejarlo corriendo

- **Linux (systemd):** crea `/etc/systemd/system/fabrica.service`:

  ```ini
  [Unit]
  Description=Fábrica de agentes
  After=network-online.target

  [Service]
  User=<usuario-con-gh-autenticado>
  WorkingDirectory=/ruta/agent-platform/fabrica
  Environment=FABRICA_TOKEN=<token>
  ExecStart=/usr/bin/python3 servidor.py
  Restart=on-failure

  [Install]
  WantedBy=multi-user.target
  ```

  Luego: `sudo systemctl enable --now fabrica`.
- **Windows:** crea una tarea en el Programador de tareas que se ejecute "al iniciar el
  sistema", con el usuario que tiene `gh` autenticado, que ejecute
  `python servidor.py` en la carpeta `fabrica` y con la variable `FABRICA_TOKEN`
  definida en las variables de entorno de ese usuario.

### Variables del servidor

| Variable | Default | Uso |
|---|---|---|
| `FABRICA_TOKEN` | (obligatoria) | Token que deben enviar los hooks. |
| `FABRICA_PUERTO` | `8787` | Puerto HTTP. |
| `FABRICA_HOST` | `0.0.0.0` | Interfaz donde escucha (toda la red local). |
| `FABRICA_DB` | `fabrica.db` | Ruta del SQLite. |
| `FABRICA_TOPIC` | `agent-factory` | Topic de los repos que se muestran. |
| `FABRICA_DUENOS` | tu usuario y tus orgs | Dónde buscar el topic. Sin esto aparecerían repos de terceros con el mismo topic. |
| `FABRICA_GITHUB_SEGUNDOS` | `120` | Frecuencia de consulta a GitHub; `0` la desactiva. |
| `FABRICA_MINUTOS_PERDIDA` | `30` | Minutos sin evento de fin para marcar una tarea como perdida. |
| `FABRICA_OCULTAR` | (vacío) | Proyectos a ocultar, separados por coma (`org/repo,Carpeta`). |

## 2. Configurar cada máquina que reporta

1. Instala o actualiza el plugin (`/plugin marketplace update agent-platform`): el hook
   viene incluido.
2. Agrega a `~/.claude/settings.json` de esa máquina:

   ```json
   {
     "env": {
       "FABRICA_URL": "http://<ip-del-servidor>:8787",
       "FABRICA_TOKEN": "<token>",
       "FABRICA_MAQUINA": "portatil-daniel"
     }
   }
   ```

   `FABRICA_MAQUINA` y `FABRICA_USUARIO` son opcionales (por defecto, el hostname y el
   usuario del sistema).
3. Abre una sesión nueva de Claude Code y pide algo que use un agente. Debe aparecer un
   trabajador en su estación.

Requisitos del hook: `python3` y `bash` en el `PATH`. En WSL, Linux y macOS ya están.
En Windows nativo hace falta Git Bash y Python; sin ellos el hook no reporta, pero
tampoco afecta la sesión.

## 3. Elegir qué proyectos se ven

- **Issues, PRs y runs:** solo de los repos con el topic `agent-factory`:
  `gh repo edit <org>/<repo> --add-topic agent-factory`.
- **Agentes trabajando:** se ven todos los proyectos de las máquinas configuradas.
  Para ocultar alguno, ponlo en `FABRICA_OCULTAR` del servidor. El nombre es
  `org/repo` si la sesión corre dentro de un repo, o el nombre de la carpeta si no
  (p. ej. un workspace con varios repos).
- La página tiene además filtros por proyecto y máquina, que solo ocultan en tu vista.

## Seguridad

- La página y `/estado` no piden autenticación: cualquiera en la red local los ve.
  No expongas el puerto a internet.
- Los hooks envían agente, descripción corta, proyecto, máquina y usuario. Nada de
  código, prompts completos ni secretos.
- El token solo protege la escritura de eventos.
