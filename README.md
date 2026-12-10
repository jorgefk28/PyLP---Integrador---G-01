# Compresión paralela de imágenes con MPI

Trabajo práctico integrador — Paradigmas y Lenguajes de Programación

El programa divide una imagen en franjas horizontales, comprime cada franja en paralelo mediante MPI y `zlib`, y reconstruye la imagen sin pérdida de información. Puede ejecutarse en una sola computadora o de forma distribuida entre varias computadoras conectadas mediante Tailscale.

## 1. Requisitos

- Ubuntu, Linux Mint u otra distribución compatible con los comandos `apt` de esta guía.
- Python 3, Open MPI, mpi4py y Pillow.
- Para la ejecución distribuida: conexión a Internet, Tailscale y OpenSSH.

Se utilizará un entorno virtual con Open MPI 5.0.10 y mpi4py 4.1.1 para mantener las mismas versiones en todos los equipos, independientemente de las versiones instaladas en el sistema operativo.

Una computadora será el **nodo coordinador (PC 1)**: inicia el programa y participa en el procesamiento. Las demás serán los **nodos remotos**. La cantidad de nodos y procesos es configurable.

## 2. Instalación y preparación del proyecto (una sola vez)

**En todas las computadoras:**

Instalar las herramientas necesarias:

```bash
sudo apt update
sudo apt install -y git curl python3 python3-venv
```

Crear el entorno virtual en la misma ruta absoluta en todos los equipos:

```bash
sudo mkdir -p /opt/mpi-integrador
sudo chown "$(id -u):$(id -g)" /opt/mpi-integrador
python3 -m venv /opt/mpi-integrador
source /opt/mpi-integrador/bin/activate
```

Instalar las dependencias:

```bash
python -m pip install --upgrade pip
python -m pip install openmpi==5.0.10 mpi4py==4.1.1 Pillow
```

Verificar la instalación:

```bash
mpirun --version
python -c 'from mpi4py import MPI; import mpi4py, PIL; print(MPI.Get_library_version()); print(mpi4py.__version__)'
```

Todos los equipos deben mostrar Open MPI 5.0.10 y mpi4py 4.1.1.

Descargar el proyecto:

```bash
mkdir -p ~/proyectos
cd ~/proyectos
git clone https://github.com/jorgefk28/PyLP---Integrador---G-01.git
cd PyLP---Integrador---G-01/mpi-integrador
```

Si el repositorio ya existe en esa ubicación, ingresar a la carpeta en lugar de clonarlo nuevamente. Todos los nodos deben disponer de la misma versión de `main.py` en esa ruta relativa a su directorio personal. La imagen de entrada debe estar disponible en el nodo coordinador.

## 3. Ejecución en una sola computadora

**Únicamente en la computadora que ejecutará el programa**, desde la carpeta `mpi-integrador`:

Ejecución secuencial:

```bash
/opt/mpi-integrador/bin/python main.py --baseline
```

Ejecución paralela local (ejemplo con cuatro procesos):

```bash
/opt/mpi-integrador/bin/mpirun -np 4 /opt/mpi-integrador/bin/python main.py --compare
```

Modificar `-np` para elegir la cantidad de procesos, según los recursos disponibles. Para la ejecución local no se necesita Tailscale, SSH ni `hostfile`.

## 4. Configuración de la ejecución distribuida (una sola vez)

### 4.1. Instalar Tailscale y SSH

**En todas las computadoras:**

```bash
sudo apt install -y openssh-server openssh-client
curl -fsSL https://tailscale.com/install.sh | sh
sudo systemctl start tailscaled
```

Si Tailscale ya está instalado, omitir su instalación.

**Únicamente en el nodo coordinador (o desde la cuenta administradora de la red):**

1. Ingresar a [Tailscale Admin Console](https://login.tailscale.com/admin/users).
2. Invitar a los demás participantes a la misma red de Tailscale (*tailnet*).
3. Cada participante debe aceptar la invitación con su propia cuenta. Autorizar la comunicación entre todos los nodos del proyecto mediante las reglas de acceso de la red.

**En todas las computadoras:**

```bash
sudo tailscale up
sudo systemctl start ssh.service
```

Si se solicita iniciar sesión, abrir el enlace indicado y seleccionar la red compartida. Si ya se utiliza otra tailnet, seleccionar el perfil correspondiente a la red del proyecto.

Obtener y compartir con el grupo la IP de Tailscale y el nombre de usuario de Linux de cada equipo:

```bash
tailscale ip -4
whoami
```

Verificar los equipos conectados:

```bash
tailscale status
```

Probar la comunicación con los demás nodos:

```bash
tailscale ping IP_REMOTA
```

Reemplazar `IP_REMOTA` por la IP real de cada uno de los otros equipos. Se debe recibir una respuesta `pong`.

### 4.2. Configurar el firewall

**En todas las computadoras que tengan UFW instalado:**

```bash
sudo ufw status
```

Si está activo, permitir el tráfico de los otros nodos a través de la interfaz de Tailscale:

```bash
sudo ufw allow in on tailscale0 from IP_REMOTA
```

Repetir con la IP real de cada otro nodo. Si UFW está inactivo o no está instalado, no es necesario configurarlo. Si se utiliza otro firewall, permitir la comunicación SSH y MPI entre los nodos autorizados. No es necesario desactivar el firewall ni abrir puertos a Internet.

### 4.3. Configurar SSH sin contraseña

**En todas las computadoras:**

Generar una clave SSH si todavía no existe un par de claves adecuado:

```bash
ssh-keygen -t ed25519
```

Aceptar la ubicación predeterminada sin sobrescribir claves existentes. Para permitir el lanzamiento automático de procesos, utilizar una clave de pruebas sin frase de contraseña en un entorno de confianza, o configurar un agente SSH apropiado.

Copiar la clave pública a cada una de las otras computadoras:

```bash
ssh-copy-id -i ~/.ssh/id_ed25519.pub USUARIO_REMOTO@IP_REMOTA
```

Reemplazar `USUARIO_REMOTO` por el nombre obtenido con `whoami` en el equipo de destino, e `IP_REMOTA` por su IP de Tailscale. Verificar la identidad del equipo al conectarse por primera vez. Durante la instalación de la clave puede solicitarse la contraseña del usuario remoto.

Cada equipo debe repetir el comando para todos los demás nodos. Nunca compartir las claves privadas.

### 4.4. Configurar los usuarios de SSH

**En todas las computadoras:**

Editar el archivo de configuración:

```bash
nano ~/.ssh/config
```

Agregar un bloque por cada otro nodo. Ejemplo con direcciones ficticias:

```sshconfig
Host 100.64.0.10
    User usuario_pc1
    IdentityFile ~/.ssh/id_ed25519

Host 100.64.0.20
    User usuario_pc2
    IdentityFile ~/.ssh/id_ed25519
```

Reemplazar las IP y los usuarios por los reales, agregar los bloques necesarios y conservar las configuraciones previas que no correspondan al proyecto. Omitir el bloque del propio equipo si se desea.

Guardar y establecer los permisos:

```bash
chmod 600 ~/.ssh/config
```

Comprobar el acceso a cada otro nodo:

```bash
ssh -o BatchMode=yes IP_REMOTA hostname
```

El comando debe mostrar el nombre del equipo remoto sin pedir contraseña. Realizar la comprobación desde todos los nodos hacia todos los demás.

## 5. Configurar los nodos y procesos

**Únicamente en el nodo coordinador**, desde la carpeta del proyecto:

```bash
cd ~/proyectos/PyLP---Integrador---G-01/mpi-integrador
nano hostfile.local
```

Agregar una línea por computadora, comenzando por el coordinador. Ejemplo para tres nodos:

```text
100.64.0.10 slots=2
100.64.0.20 slots=2
100.64.0.30 slots=2
```

Las IP son ficticias: sustituirlas por las obtenidas con `tailscale ip -4`. Agregar o quitar líneas según la cantidad de equipos participantes. No duplicar nodos ni dejar direcciones de ejemplo.

`slots` establece la capacidad de procesos asignable a cada nodo. Elegir un valor acorde a los recursos del equipo. La cantidad total de procesos no debe superar la suma de los slots ni la altura en píxeles de la imagen.

| Computadoras | Slots por computadora | Procesos para usar todos los slots |
| ---: | ---: | ---: |
| 2 | 2 | 4 |
| 3 | 2 | 6 |
| 4 | 2 | 8 |
| N | 2 | 2 × N |

Utilizar un archivo local evita modificar el `hostfile` de ejemplo del repositorio. No publicar archivos con direcciones IP reales; agregar `hostfile.local` a `.git/info/exclude` o a `.gitignore`.

## 6. Verificar el funcionamiento del clúster

**Únicamente en el nodo coordinador**, desde `mpi-integrador`:

Calcular la cantidad de nodos definidos en el archivo:

```bash
NP=$(awk 'NF && $1 !~ /^#/ {n++} END {print n+0}' hostfile.local)
echo "$NP"
```

Probar el lanzamiento y la comunicación de los procesos MPI (uno por computadora):

```bash
/opt/mpi-integrador/bin/mpirun \
    --prefix /opt/mpi-integrador \
    --hostfile hostfile.local \
    --map-by node \
    --mca btl_tcp_if_include tailscale0 \
    --prtemca oob_tcp_if_include tailscale0 \
    --wdir /tmp -np "$NP" \
    /opt/mpi-integrador/bin/python \
    -c 'from mpi4py import MPI; c=MPI.COMM_WORLD; print("Rank:", c.Get_rank(), "Equipo:", MPI.Get_processor_name(), "Total:", c.allreduce(1))'
```

Debe aparecer un proceso por equipo y el valor `Total` debe coincidir con la cantidad de nodos. Los demás equipos no necesitan ejecutar `mpirun`.

## 7. Ejecutar el proyecto de forma distribuida

**Únicamente en el nodo coordinador**, desde `mpi-integrador`:

```bash
NP=$(awk 'NF && $1 !~ /^#/ {n++} END {print n+0}' hostfile.local)

/opt/mpi-integrador/bin/mpirun \
    --prefix /opt/mpi-integrador \
    --hostfile hostfile.local \
    --map-by node \
    --mca btl_tcp_if_include tailscale0 \
    --prtemca oob_tcp_if_include tailscale0 \
    --wdir /tmp -np "$NP" \
    bash -c 'cd "$HOME/proyectos/PyLP---Integrador---G-01/mpi-integrador" && exec /opt/mpi-integrador/bin/python main.py --compare'
```

El ejemplo utiliza un proceso por computadora. Para utilizar dos por computadora (si todos tienen al menos dos slots), reemplazar `-np "$NP"` por `-np "$((NP * 2))"`. También se puede indicar una cantidad específica de procesos, siempre dentro de la capacidad configurada.

`--map-by node` distribuye los procesos de forma rotativa entre los equipos. El proceso de rank 0 lee la imagen y genera el archivo de salida; debe estar en el coordinador para esta configuración.

Se invoca directamente el entorno virtual porque el script `run_cluster.sh` del repositorio utiliza el Python del sistema. No es necesario modificar el código del proyecto.

Los parámetros opcionales de `main.py` permiten personalizar la ejecución:

| Parámetro | Función | Valor predeterminado |
| --- | --- | --- |
| `--input` | Imagen de entrada | `imagen.jpg` |
| `--output` | Imagen reconstruida | `imagen_reconstruida.png` |
| `--level` | Nivel de compresión zlib (0 a 9) | `6` |
| `--compare` | Comparación con la ejecución secuencial | Activado en el comando de esta guía |

Para conservar los resultados de varias ejecuciones, agregar por ejemplo `--output reconstruida_8.png` después de `--compare`, dentro de las comillas del comando remoto.

## 8. Resultados esperados

El programa muestra la distribución por proceso y equipo, el tamaño de los datos comprimidos, la reducción de tamaño, los tiempos de cada etapa y el speedup de la compresión respecto a la ejecución secuencial.

La integridad de la imagen se confirma mediante:

```text
Reconstrucción correcta: True
```

El archivo generado por defecto es `imagen_reconstruida.png`, en el directorio del proyecto del coordinador. El speedup reportado corresponde a la fase de compresión, no al tiempo total del programa.

## 9. Finalizar y volver a ejecutar otro día

### Desconectarse

Una vez finalizada la ejecución MPI, **en todas las computadoras**:

```bash
sudo tailscale down
```

Opcionalmente, detener SSH si no se necesita para otras tareas:

```bash
sudo systemctl stop ssh.socket ssh.service
```

Si el entorno virtual está activo en la terminal, se puede salir con `deactivate`.

### Volver a conectarse

**En todas las computadoras:**

```bash
sudo systemctl start tailscaled
sudo tailscale up
sudo systemctl start ssh.service
tailscale status
```

**Únicamente en el nodo coordinador:**

```bash
cd ~/proyectos/PyLP---Integrador---G-01/mpi-integrador
```

Repetir el comando del apartado 7. No es necesario activar el entorno virtual manualmente porque se utilizan rutas absolutas.

Las instalaciones, claves SSH, reglas de firewall y configuraciones permanecen guardadas. Si cambia el código, actualizar los archivos en todos los nodos; si cambian las IP o los equipos participantes, actualizar `hostfile.local` y las configuraciones de SSH correspondientes.

## Referencias

- [Instalación de mpi4py](https://mpi4py.readthedocs.io/en/stable/install.html)
- [Open MPI: lanzamiento mediante SSH](https://docs.open-mpi.org/en/v5.0.x/launching-apps/ssh.html)
- [Tailscale](https://tailscale.com/kb/)
