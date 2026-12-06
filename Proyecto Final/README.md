# Compresión paralela de imágenes con MPI

Caso práctico de **procesamiento paralelo con memoria distribuida** usando
`mpi4py`. El proceso 0 (maestro) divide una imagen en franjas horizontales y
las reparte entre los procesos con `MPI_Scatter`. Cada proceso comprime su
franja con `zlib` en paralelo y el maestro las recolecta con `MPI_Gather`,
reconstruye la imagen, verifica que sea idéntica byte a byte y la guarda.

El mismo código corre **sin cambios en una sola PC o en varias PCs**, porque
solo el proceso 0 toca archivos y todos los datos viajan por operaciones
colectivas de MPI.

## Requisitos

En **cada** máquina que participe (una o varias):

- Python 3
- `mpi4py`
- Pillow (`PIL`)
- una implementación de MPI: **OpenMPI** o **MPICH**

```bash
# Debian/Ubuntu
sudo apt-get install -y openmpi-bin libopenmpi-dev python3-pip
pip3 install mpi4py pillow
```

> Importante: la misma versión de Python, `mpi4py`, Pillow y OpenMPI en todas
> las PCs. Las operaciones colectivas serializan objetos con pickle, así que
> versiones muy distintas entre nodos pueden fallar.

## Uso en una sola PC

```bash
cd "Proyecto Final"

# Corrida paralela con 4 procesos locales + baseline y speedup
mpirun -np 4 python3 main.py --compare

# Baseline secuencial puro (1 proceso, sin paralelismo)
python3 main.py --baseline

# Opciones
python3 main.py --help
```

## Uso en varias PCs (cluster)

1. **Red y nombres**: que todas las PCs se vean por red y resuelvan por nombre.
   En cada PC editá `/etc/hosts` (o usá DNS):

   ```
   192.168.0.10  pc-master
   192.168.0.11  pc-nodo1
   192.168.0.12  pc-nodo2
   ```

2. **SSH sin contraseña** desde la PC lanzadora hacia todas las demás
   (MPI arranca procesos remotos por SSH):

   ```bash
   # en cada nodo: instalar servidor ssh
   sudo apt-get install -y openssh-server
   # en la PC lanzadora: generar clave y copiarla a cada nodo
   ssh-keygen -t rsa        # Enter 3 veces
   ssh-copy-id pc-nodo1
   ssh-copy-id pc-nodo2
   # probar
   ssh pc-nodo1 hostname
   ```

3. **Mismo código en todas las PCs**: `main.py` debe existir en la **misma ruta**
   en todos los nodos (o usar un home compartido por NFS). La imagen de entrada
   (`imagen.jpg`) solo la necesita el proceso 0.

4. **Editar `hostfile`** con las PCs y sus slots:

   ```
   pc-master  slots=2
   pc-nodo1   slots=2
   pc-nodo2   slots=2
   ```

5. **Firewall**: permitir el tráfico de MPI entre los nodos (OpenMPI usa TCP;
   en una LAN de confianza alcanza con habilitar la subred, o desactivar el
   firewall en esa interfaz).

6. **Ejecutar** (desde la PC lanzadora, en el directorio del proyecto):

   ```bash
   # con el script de ayuda
   ./run_cluster.sh 6 hostfile

   # o directo
   mpirun --hostfile hostfile -np 6 python3 main.py --compare
   ```

   La salida muestra, por cada `rank`, el `host` donde corrió: si aparecen
   varios hosts distintos, la ejecución quedó efectivamente distribuida.

## Baseline y speedup

- `--baseline` corre la compresión **secuencial** (1 proceso) y sirve de
  referencia "convencional".
- `--compare` (en modo paralelo) corre además un baseline secuencial de las
  **mismas N franjas** y calcula el **speedup** de la fase de compresión.

Para el informe conviene correr `-np 1, 2, 4, 8...` y graficar tiempo vs.
procesos, más la comparación 1 PC vs. cluster.

## Experimento automático (tabla + gráfico)

`experiment.py` corre la batería de procesos y genera `resultados.csv`,
`resultados.md` (tabla Markdown) y los gráficos `speedup.png` / `tiempo.png`.

```bash
# En una PC con MPI (OpenMPI + mpi4py):
python3 experiment.py --mode real --procs 1,2,4,8,16 --reps 3

# En el cluster (varias PCs), usando el hostfile:
python3 experiment.py --mode real --procs 1,2,4,8,16 --reps 3 --hostfile hostfile

# Sin MPI instalado, emula la fase de compresión con procesos locales:
python3 experiment.py --mode emulate --procs 1,2,4,8,16 --reps 3
```

Salidas en `experimento/`: `resultados.csv`, `resultados.md`, `speedup.png`,
`tiempo.png`. La métrica es
`speedup = t_compresión_secuencial / t_compresión_paralela`.

## Salida esperada (ejemplo)

```
--- Distribución por proceso ---
  [rank  0] host=pc-master  filas= 540  orig= 6220800 B  comp=... B  t=... ms
  [rank  1] host=pc-nodo1   filas= 540  orig= 6220800 B  comp=... B  t=... ms
  ...
--- Resultados ---
Bytes originales:        ...
Bytes comprimidos:       ...
Reducción de tamaño:     ~29.7%
Reconstrucción correcta: True
...
```

## Notas y limitaciones

- `N` (procesos) debe ser **≤ alto de la imagen** (2160 en la foto de ejemplo).
- El speedup está acotado por la **Ley de Amdahl**: solo la compresión es
  paralela; la lectura, el `scatter`/`gather` y la reconstrucción son seriales
  en el maestro. Con imágenes chicas, el costo de comunicación puede superar
  la ganancia (en varias PCs, incluso hacerlo más lento que en una sola).
- Comprimir por franjas da un tamaño total apenas mayor que comprimir la
  imagen entera (zlib reinicia su ventana en cada franja). `--compare` muestra
  ese sobrecosto en bytes y en %.
- Para imágenes enormes, la versión con colectivas basadas en objetos mantiene
  las franjas crudas en memoria del maestro. Una mejora futura es usar
  `Scatterv`/`Gatherv` con NumPy para transmitir sin copias extra.
