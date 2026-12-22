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
    luz verde viaja desde EVI hasta la máquina. Si el tech-lead llama a otro agente, la luz es naranja,
    sale de la máquina del tech-lead y vuelve cuando el agente entrega. Va por un carril propio, al
    lado y por encima del verde, para que se vean las dos; las flechas marcan hacia dónde va cada una.
  - **Perímetro:** el marco de cada agente y de la oficina cambia de color (`PERIMETRO`). Verde: libre o en
    reposo. Amarillo: trabajando, o escribiendo, hablando o leyendo en la oficina. Naranja: agente llamado por
    el tech-lead, o te toca responder. Violeta: en la oficina, esperando a EVI o a los agentes. Azul: terminó
    (un minuto en los agentes, `AZUL_DURA`, y vuelve a verde). Rojo: falló, se canceló o se perdió; dura
    una hora o hasta que el agente vuelva a trabajar.
  - **Jerarquía:** se lee por tono: la plataforma es el área, las losas más claras son
    sus zonas y cada agente tiene su base con perímetro. Los nombres de áreas y zonas van en el
    borde más cercano a quien mira.
  - **Nombre del agente:** aparece al pasar el puntero, al elegirlo o mientras trabaja.
  - **Moverse:** arrastrar desplaza, la rueda acerca y el clic derecho (o `Q` y `E`) gira los 360°.
  - **Enfocar:** un clic en la máquina, en su nombre, en la lista o en el minimapa acerca la cámara
    y abre su ficha. Con una máquina enfocada, arrastrar gira alrededor de ella. `←` y `→` pasan de
    un agente a otro, primero los que trabajan; `Esc` vuelve a la vista general.
  - **Oficina de quien encarga:** junto a la plaza de EVI, la persona con sesión en el chat trabaja en su
    escritorio. Teclea cuando escribes, habla cuando usas la voz, espera mientras EVI piensa, lee la
    respuesta, toma café mientras trabajan los agentes, levanta la mano si hay algo por aprobar o
    responder, y celebra o se preocupa cuando termina un encargo. Tras 90 s sin actividad descansa.
    Al pasar el puntero saluda y aparece su nombre; con un clic, abre su ficha con lo que está pendiente. El chat avisa por
    `BroadcastChannel` (mismo navegador y dirección) y solo manda el estado y el nombre, nunca el texto.
    Las poses están en `poseDe` y los rasgos en `construirOficina`; `?persona=<estado>` fuerza una pose
    (`escribe`, `habla`, `espera`, `agentes`, `lee`, `aprobar`, `celebra`, `falla`, `inactivo`,
    `descanso`, `saludo`).
  - **Capi, el capibara:** pasea solo por toda la planta con una mandarina en la cabeza. Corre, olfatea,
    se revuelca, persigue su cola, duerme, se sienta a ver al agente que trabaja y brinca cuando uno
    termina. Al pasar el puntero saluda y con un clic se deja consentir. Rodea los obstáculos con un
    mapa que `mapearPaso` saca de la maqueta al construirla, así que respeta las áreas y máquinas
    nuevas. `?capi=<modo>` fuerza una pose (los modos están en `CAPI_TEXTO`).
  - **Seguir la actividad:** la cámara va sola a la máquina que se enciende.
  - La **pantalla gigante** muestra los datos de `/estado`. Un área sin agentes se dibuja con
    edificios apagados.
- **Modo claro u oscuro** (botón ☀/☾, se guarda en el navegador; `?tema=claro` lo fuerza).
  three.js 0.170 llega desde jsDelivr.
- **Mapa** (`?vista=mapa`): un lienzo con tarjetas conectadas, al estilo de n8n. Se arrastra, la rueda
  acerca y «Ver todo» lo ajusta. Tiene dos modos, que se recuerdan en el navegador:
  - **Flujo del encargo:** quién lo pidió, EVI, el tech-lead, cada agente que llamó y el resultado. Los
    agentes que trabajaron a la vez van en la misma columna (`tandas`). Muestra el turno actual del encargo
    más reciente, o el que elijas en la lista; un clic en una tarjeta abre su detalle.
  - **Todos los agentes** (`&mapa=todos`): un organigrama de arriba abajo: las personas, EVI, el tech-lead
    (con los de su misma zona al lado), las demás zonas con sus agentes y, abajo, una carpeta por proyecto con sus repos. La línea al repo sale
    del agente que trabaja en él; del tech-lead, solo si no llamó a nadie. Los repos vienen del motor de
    encargos (`proyectos` en `/api/opciones`); sin él, solo se ven los que tienen actividad. Las líneas van por
    pasillos libres (`ruta`), nunca debajo de una tarjeta. Siempre se ve de quién recibe trabajo cada agente (el tech-lead y los de su zona, de EVI; los demás, del tech-lead) y, animado, el trabajo en curso. Las conexiones entre
    agentes, que salen de la definición de cada uno, aparecen al pasar el puntero o elegir uno.

Las áreas se definen en `areas.json`: nombre, carpeta de agentes y nombre de cada zona. Un área
sin `agentes` se dibuja con edificios apagados. El servidor arma el catálogo (`GET /catalogo`)
desde ese archivo y desde la cabecera de cada agente.

La ficha de cada agente tiene tres pestañas: **Ficha**, **Hablar** (conversación directa, con o sin
repositorio) y **Reportes** (sus respuestas y lo que le entregó al tech-lead). Hablar y Reportes usan
el motor de encargos de EVI (`evi/encargos/motor.py`), así que solo funcionan si la página llega por la
puerta de EVI, con una cuenta de administrador. Abierta directo en el puerto 8787, la fábrica sigue
siendo solo una vista.

El **encargo en curso** sale a la izquierda: una burbuja 📦 que se desenrolla sola con sus pasos y se
recoge al terminar. El detalle de cada paso sale al pasar el cursor; con varios encargos, ‹ › cambia de
uno a otro. Los agentes que llama el tech-lead salen debajo de «Trabajando». Sin nada en curso, al tocarla muestra el último. El botón **📦 Encargos** abre todos
(en cola, trabajando, los que esperan respuesta y los terminados) con el resultado de cada uno.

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
