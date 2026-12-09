#!/usr/bin/env bash
# Uso: bash run_cluster.sh <procesos> [hostfile] [argumentos de main.py]
#
# Lanza main.py en varios nodos con Open MPI (4.x o 5.x) sobre Tailscale.
# El hostfile decide cuantos nodos y cuantos procesos por nodo se usan.
#
# Variables opcionales:
#   MPI_REMOTE_DIR  ruta del proyecto en cada nodo; se expande de forma
#                   remota, asi que $HOME se resuelve en cada maquina.
#   MPI_IFACE       interfaz de red para MPI (default: tailscale0).
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"

NP="${1:?Uso: bash run_cluster.sh <procesos> [hostfile] [argumentos de main.py]}"
shift
HOSTFILE="${1:-hostfile}"
if (($#)); then shift; fi

REMOTE_DIR="${MPI_REMOTE_DIR:-\$HOME/proyectos/PyLP---Integrador---G-01/mpi-integrador}"
IFACE="${MPI_IFACE:-tailscale0}"

# Open MPI 5.x delega el runtime en PRRTE y acepta --prtemca; la serie 4.x no
# conoce esa opcion y configura su propio OOB con --mca.
MPI_MAJOR="$(mpirun --version 2>/dev/null |
    head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | cut -d. -f1 || true)"
if [[ "${MPI_MAJOR:-4}" -ge 5 ]]; then
    RUNTIME_MCA=(--prtemca oob_tcp_if_include "$IFACE")
else
    RUNTIME_MCA=(--mca oob_tcp_if_include "$IFACE")
fi

exec mpirun --hostfile "$HOSTFILE" --map-by node \
    --mca btl_tcp_if_include "$IFACE" \
    "${RUNTIME_MCA[@]}" \
    -np "$NP" bash -c "cd \"${REMOTE_DIR}\" && exec /usr/bin/python3 main.py --compare \"\$@\"" _ "$@"
