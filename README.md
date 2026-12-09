# Compresión paralela de imágenes con MPI

**Trabajo práctico integrador — Paradigmas y Lenguajes de Programación**

El programa divide una imagen en franjas horizontales, las distribuye mediante MPI, las comprime con `zlib` y reconstruye la imagen sin pérdida de los píxeles RGB. Puede ejecutarse en una sola computadora o en varias conectadas por Internet mediante Tailscale.

## 1. Instalación (una sola vez)

En cada computadora, utilizar Ubuntu. Si se utiliza Windows y aún no se dispone de Ubuntu, instalar WSL desde PowerShell como administrador con `wsl --install -d Ubuntu` y completar la configuración de usuario.

En Ubuntu, instalar las dependencias:

```bash
sudo apt update
sudo apt install -y git python3 openmpi-bin libopenmpi-dev python3-mpi4py python3-pil
```

Sirve Open MPI 4.x o 5.x, pero **todos los equipos deben usar la misma serie** (no mezclar 4.1.6 con 5.0.x). Verificar con `ompi_info --version` y `/usr/bin/python3 -c 'from mpi4py import MPI; import PIL; print(MPI.Get_library_version())'`.

`run_cluster.sh` detecta la versión y ajusta solo los parámetros del runtime, porque Open MPI 5.x los delega en PRRTE y 4.x no: no hace falta editar nada al respecto.

En la computadora principal, clonar el repositorio si aún no existe:

```bash
mkdir -p ~/proyectos
cd ~/proyectos
git clone https://github.com/jorgefk28/PyLP---Integrador---G-01.git
```

Entrar a la carpeta del programa (en una copia actualizada del repositorio):

```bash
cd ~/proyectos/PyLP---Integrador---G-01/mpi-integrador
```

Estructura:

```text
PyLP---Integrador---G-01/
├── README.md
├── Consigna.md
├── experimento/
└── mpi-integrador/
    ├── main.py
    ├── experiment.py
    ├── run_cluster.sh
    ├── hostfile
    └── imagen.jpg
```

No se necesitan copias adicionales de estos archivos. `run_cluster.sh` se ejecuta desde `mpi-integrador` y ubica el proyecto en cada nodo a partir de `$HOME`.

## 2. Ejecutar en una sola computadora

Desde `mpi-integrador`:

```bash
# Secuencial
/usr/bin/python3 main.py --baseline

# Paralela local
mpirun -np 2 /usr/bin/python3 main.py --compare
mpirun -np 4 /usr/bin/python3 main.py --compare
```

Para el modo local no se necesita SSH, Tailscale ni el hostfile.

## 3. Preparar varias computadoras (una sola vez)

El diseño no está limitado a dos equipos: sirve para cualquier cantidad de nodos. **PC 1** inicia las ejecuciones y también procesa una parte de la imagen; el resto de los equipos ejecuta los procesos remotos y no debe iniciar `mpirun`.

Los ejemplos usan cuatro computadoras, que es el caso más grande verificado en el `hostfile` de ejemplo. Para dos, se ignoran las dos últimas líneas.

### En todas las PC

Instalar las dependencias de la sección 1 y luego SSH y Tailscale (omitir la instalación si ya se realizó):

```bash
sudo apt install -y openssh-server openssh-client curl
curl -fsSL https://tailscale.com/install.sh | sh
sudo service tailscaled start
sudo tailscale up
sudo service ssh start
```

Incorporar los equipos a la misma red privada de Tailscale. La persona administradora puede invitar a los compañeros desde [el panel de Tailscale](https://login.tailscale.com/admin/users), sin compartir contraseñas. Autorizar las comunicaciones entre los nodos.

Consultar los datos de cada equipo:

```bash
tailscale ip -4
whoami
hostname
```

Anotar la IP de Tailscale y el usuario Linux de cada PC. En lo que sigue, `100.64.0.10` y `usuario_pc2` son ejemplos: reemplazarlos por los valores reales.

### Solo en PC 1: configurar SSH

```bash
# Generar una clave solo si no existe (no sobrescribir una existente).
ssh-keygen -t ed25519

# Repetir con la IP y el usuario de cada PC remota.
ssh-copy-id usuario_pc2@100.64.0.20
ssh-copy-id usuario_pc3@100.64.0.30
ssh-copy-id usuario_pc4@100.64.0.40

nano ~/.ssh/config
```

Al conectar por primera vez, verificar la huella del equipo remoto antes de aceptarla. Agregar a `~/.ssh/config` una entrada por nodo (sin borrar otras):

```sshconfig
Host 100.64.0.20
    User usuario_pc2
    IdentityFile ~/.ssh/id_ed25519

Host 100.64.0.30
    User usuario_pc3
    IdentityFile ~/.ssh/id_ed25519

Host 100.64.0.40
    User usuario_pc4
    IdentityFile ~/.ssh/id_ed25519
```

```bash
chmod 600 ~/.ssh/config
ssh -o BatchMode=yes 100.64.0.20 hostname
ssh -o BatchMode=yes 100.64.0.30 hostname
ssh -o BatchMode=yes 100.64.0.40 hostname
```

Cada comando debe mostrar el nombre del equipo remoto sin pedir contraseña. Si la clave tiene frase de paso, cargarla con `ssh-agent` y `ssh-add ~/.ssh/id_ed25519`.

### Solo en PC 1: preparar el código remoto

Cada nodo debe tener `main.py` e `imagen.jpg` en la **misma ruta relativa a su `$HOME`**, porque es la que usa `run_cluster.sh`. Desde `mpi-integrador`:

```bash
for ip in 100.64.0.20 100.64.0.30 100.64.0.40; do
  ssh "$ip" 'mkdir -p "$HOME/proyectos/PyLP---Integrador---G-01/mpi-integrador"'
  scp main.py imagen.jpg "$ip:proyectos/PyLP---Integrador---G-01/mpi-integrador/"
done
```

No es necesario clonar el repositorio en las PC remotas si se usa esta copia. Repetir el `scp` cuando cambie `main.py` o la imagen. Si el proyecto se guarda en otra ubicación, no cambiar la ruta del `for`: indicarla una sola vez con la variable `MPI_REMOTE_DIR` (ver sección 4). Los archivos permanecen dentro del proyecto de cada usuario, incluso después de apagar las PC.

### Solo en PC 1: configurar `hostfile`

Editar `hostfile` dentro de `mpi-integrador`. Una línea por equipo, con la IP del coordinador primero y `slots` igual a la cantidad de procesos por equipo:

```text
100.64.0.10 slots=2   # PC 1 - coordinador
100.64.0.20 slots=2   # PC 2
100.64.0.30 slots=2   # PC 3
100.64.0.40 slots=2   # PC 4
```

Con cuatro nodos y `slots=2`, el máximo es `-np 8`. Para usar dos computadoras, dejar solo dos líneas (o pasar un hostfile alternativo como segundo argumento). No publicar IP ni usuarios reales innecesariamente en el repositorio: antes de subir cambios, reemplazarlas por las de ejemplo `100.64.0.1x`.

## 4. Ejecutar en varias computadoras (cada jornada)

**En todas las PC**, abrir Ubuntu y activar los servicios si no están activos:

```bash
sudo service tailscaled start
sudo tailscale up
sudo service ssh start
```

**En las PC 2, 3 y 4**, dejar Ubuntu abierto y la conexión activa. No es necesario ejecutar el programa manualmente.

**En PC 1**, desde `mpi-integrador`:

```bash
tailscale ping 100.64.0.20
ssh -o BatchMode=yes 100.64.0.20 hostname
bash run_cluster.sh 4
bash run_cluster.sh 8
```

Comprobar que aparezcan los nombres de todas las computadoras, que el rank 0 esté en PC 1 y que el resultado sea `Reconstrucción correcta: True`. La imagen reconstruida queda en PC 1 como `imagen_reconstruida.png`.

| Procesos (`-np`) | PC 1 | PC 2 | PC 3 | PC 4 |
| --- | --- | --- | --- | --- |
| 2 | 1 | 1 | — | — |
| 4 | 1 | 1 | 1 | 1 |
| 8 | 2 | 2 | 2 | 2 |

`--map-by node` reparte los procesos entre los nodos del hostfile en forma rotativa (round-robin), así que también se puede usar `-np 6` (2, 2, 1, 1) o `-np 12` si cada equipo tiene `slots=3`. El límite real es la cantidad total de `slots` y la cantidad de filas de la imagen.

Variables opcionales del lanzador:

```bash
# Proyecto guardado en otra ruta (se expande en cada nodo, $HOME incluido)
MPI_REMOTE_DIR='$HOME/tp/mpi-integrador' bash run_cluster.sh 8

# Otra interfaz de red, si Tailscale no usa tailscale0
MPI_IFACE=tailscale0 bash run_cluster.sh 8
```

Argumentos extra se pasan a `main.py`:

```bash
bash run_cluster.sh 8 hostfile --level 9 --input otra.jpg
```

El script fuerza la interfaz `tailscale0` tanto en el plano de datos (`btl_tcp_if_include`) como en el arranque de MPI (runtime), con el parámetro que corresponda a la versión de Open MPI instalada.

## 5. Experimentos y resultados

Ejecutar únicamente en PC 1, desde `mpi-integrador`:

```bash
# Una computadora
/usr/bin/python3 experiment.py --mode real --procs 1,2,4 --reps 3 --outdir experimento_local

# Cuatro computadoras (hasta 8 procesos con slots=2)
/usr/bin/python3 experiment.py --mode real --procs 4,8 --reps 3 --hostfile hostfile --outdir experimento_distribuido
```

`experiment.py` reutiliza `run_cluster.sh` cuando recibe `--hostfile`, así que la configuración de nodos es la misma que en la sección 4.

Para el experimento local del informe, ampliar `--procs` a `1,2,4,8,16` si el equipo dispone de recursos suficientes; el lanzador local permite sobreasignación de procesos.

Cada experimento genera `resultados.csv`, `resultados.md`, `speedup.png` y `tiempo.png` con las medianas de las repeticiones. Guardar también la salida de las pruebas manuales como evidencia de los hosts y los tiempos de Scatter/Gather, que no se exportan en el CSV original.

El speedup corresponde a la fase de compresión, no al tiempo total. La comunicación entre equipos por Internet puede hacer que el tiempo total distribuido sea mayor que el local: el Scatter y el Gather mueven la imagen completa en bytes RGB (24 MB para `imagen.jpg`), mientras que comprimirla tarda del orden de un segundo. Las mediciones utilizan `imagen.jpg` y nivel de compresión 6 por defecto.

## 6. Problemas frecuentes

| Problema | Solución |
| --- | --- |
| No hay conexión | Revisar `tailscale status`, las IP y los permisos de la red privada. |
| SSH pide contraseña | Revisar la clave pública, el usuario y `~/.ssh/config`. |
| `mpirun: Error: unknown option "--prtemca"` | Usar la versión actual de `run_cluster.sh`, que elige el parámetro según la versión de Open MPI. |
| `cd: No such file or directory` en un nodo | La ruta del proyecto no coincide; ajustar `MPI_REMOTE_DIR` o repetir el `scp` de la sección 3. |
| No encuentra `main.py` | Comprobar que exista en `mpi-integrador` en todos los equipos. |
| `not enough slots available` | Subir `slots` en el `hostfile` o bajar `-np`. |
| MPI se bloquea | Revisar versiones de MPI (misma serie en todos los nodos), Tailscale, SSH y que el firewall permita el tráfico entre los nodos autorizados. No desactivar el firewall. |
| Las IP cambiaron | Actualizar el `hostfile`, `~/.ssh/config` y los comandos con las nuevas IP. |

Para comprobar el intercambio MPI entre nodos (PC 1):

```bash
mpirun --hostfile hostfile --map-by node \
    --mca btl_tcp_if_include tailscale0 -np 4 /usr/bin/python3 -c \
    'from mpi4py import MPI; c=MPI.COMM_WORLD; print(c.Get_rank(), MPI.Get_processor_name(), c.allgather(c.Get_rank()))'
```

Debe imprimir los cuatro ranks, con los nombres de los cuatro equipos. Al terminar, esperar a que MPI finalice. Si se desea cerrar los servicios, en cada PC ejecutar `sudo service ssh stop`, `sudo tailscale down` y `sudo service tailscaled stop`. No eliminar las claves ni cerrar la sesión de la cuenta de Tailscale: se reutilizan en la próxima jornada.

**Alcance:** los comandos de red están basados en la ejecución distribuida realizada por el grupo con Ubuntu/WSL y Open MPI. La configuración para cuatro nodos y los scripts adaptados deben verificarse en los equipos antes de registrar las mediciones definitivas.
