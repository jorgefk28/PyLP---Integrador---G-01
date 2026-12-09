# Compresión paralela de imágenes con MPI

**Trabajo práctico integrador — Paradigmas y Lenguajes de Programación**

El programa divide una imagen en franjas horizontales, las reparte con MPI, las comprime con `zlib` y reconstruye la imagen sin pérdida. Corre en una PC o en varias conectadas por Tailscale.

## 1. Instalación (una sola vez)

Ubuntu, o WSL si se usa Windows (`wsl --install -d Ubuntu`).

```bash
sudo apt update
sudo apt install -y git python3 openmpi-bin libopenmpi-dev python3-mpi4py python3-pil
```

Todos los equipos con la misma serie de Open MPI (4.x o 5.x):

```bash
ompi_info --version
/usr/bin/python3 -c 'from mpi4py import MPI; import PIL; print(MPI.Get_library_version())'
```

```bash
mkdir -p ~/proyectos && cd ~/proyectos
git clone https://github.com/jorgefk28/PyLP---Integrador---G-01.git
cd PyLP---Integrador---G-01/mpi-integrador
```

## 2. Una PC

```bash
/usr/bin/python3 main.py --baseline
mpirun -np 4 /usr/bin/python3 main.py --compare
```

No requiere SSH, Tailscale ni hostfile.

## 3. Varias PC (una sola vez)

PC 1 lanza las ejecuciones y también procesa una parte. Las demás solo reciben procesos: no ejecutan `mpirun`.

En todas las PC:

```bash
sudo apt install -y openssh-server openssh-client curl
curl -fsSL https://tailscale.com/install.sh | sh
sudo service tailscaled start
sudo tailscale up
sudo service ssh start
```

Unir los equipos a la misma red de Tailscale y autorizar el tráfico entre nodos. Anotar `tailscale ip -4` y `whoami` de cada uno.

En PC 1, acceso sin contraseña a cada nodo:

```bash
ssh-keygen -t ed25519    # solo si no existe
ssh-copy-id usuario_pc2@100.64.0.20
ssh-copy-id usuario_pc3@100.64.0.30
ssh-copy-id usuario_pc4@100.64.0.40
```

Una entrada por nodo en `~/.ssh/config`:

```sshconfig
Host 100.64.0.20
    User usuario_pc2
    IdentityFile ~/.ssh/id_ed25519
```

```bash
chmod 600 ~/.ssh/config
ssh -o BatchMode=yes 100.64.0.20 hostname
```

Debe responder con el nombre del equipo, sin pedir contraseña, para cada nodo.

En PC 1, copiar el código a los nodos remotos (misma ruta relativa al `$HOME` en todos):

```bash
for ip in 100.64.0.20 100.64.0.30 100.64.0.40; do
  ssh "$ip" 'mkdir -p "$HOME/proyectos/PyLP---Integrador---G-01/mpi-integrador"'
  scp main.py imagen.jpg "$ip:proyectos/PyLP---Integrador---G-01/mpi-integrador/"
done
```

Repetir el `scp` cuando cambie `main.py`.

En PC 1, `hostfile` con una línea por equipo, el coordinador primero:

```text
100.64.0.10 slots=2   # PC 1
100.64.0.20 slots=2   # PC 2
100.64.0.30 slots=2   # PC 3
100.64.0.40 slots=2   # PC 4
```

`slots` es la cantidad de procesos por equipo: cuatro nodos con `slots=2` permiten hasta `-np 8`. Para dos PC, dejar dos líneas. No publicar IP reales.

## 4. Ejecutar

En todas las PC:

```bash
sudo service tailscaled start && sudo tailscale up && sudo service ssh start
```

En PC 1, desde `mpi-integrador`:

```bash
ssh -o BatchMode=yes 100.64.0.20 hostname   # verificar SSH
bash run_cluster.sh 4                       # 1 proceso por equipo
bash run_cluster.sh 8                       # 2 procesos por equipo
```

Deben aparecer los nombres de todos los equipos, rank 0 en PC 1 y `Reconstrucción correcta: True`. La imagen queda en PC 1 como `imagen_reconstruida.png`.

| `-np` | Reparto |
| --- | --- |
| 2 | 1 por equipo, 2 equipos |
| 4 | 1 por equipo, 4 equipos |
| 8 | 2 por equipo, 4 equipos |

`--map-by node` reparte en forma rotativa, así que `-np 6` en cuatro nodos da 2-2-1-1. Si el proyecto está en otra ruta, usar `MPI_REMOTE_DIR='$HOME/tp/mpi-integrador' bash run_cluster.sh 8`. Los argumentos extra van a `main.py`: `bash run_cluster.sh 8 hostfile --level 9`.

## 5. Experimentos

```bash
# Una computadora
/usr/bin/python3 experiment.py --mode real --procs 1,2,4 --reps 3 --outdir experimento_local

# Cuatro computadoras
/usr/bin/python3 experiment.py --mode real --procs 4,8 --reps 3 --hostfile hostfile --outdir experimento_distribuido
```

Genera `resultados.csv`, `resultados.md`, `speedup.png` y `tiempo.png` con las medianas de las repeticiones. El speedup mide solo la fase de compresión: el Scatter y el Gather mueven los 24 MB de la imagen, así que el tiempo total distribuido puede superar al local.

## 6. Problemas frecuentes

| Problema | Solución |
| --- | --- |
| SSH pide contraseña | Revisar la clave pública, el usuario y `~/.ssh/config`. |
| `cd: No such file or directory` en un nodo | Ajustar `MPI_REMOTE_DIR` o repetir el `scp`. |
| `not enough slots available` | Subir `slots` en el hostfile o bajar `-np`. |
| MPI se bloquea | Misma serie de Open MPI en todos los equipos y firewall permitiendo Tailscale. |
| Las IP cambiaron | Actualizar el hostfile y `~/.ssh/config`. |

Comprobar el intercambio MPI entre nodos, desde PC 1:

```bash
mpirun --hostfile hostfile --map-by node --mca btl_tcp_if_include tailscale0 -np 4 \
  /usr/bin/python3 -c 'from mpi4py import MPI; c=MPI.COMM_WORLD; print(c.Get_rank(), MPI.Get_processor_name())'
```

Debe imprimir los cuatro ranks con los nombres de los cuatro equipos.
