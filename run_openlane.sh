#!/bin/bash
set -e

# Use the latest published correct openlane image
IMAGE_NAME="ghcr.io/the-openroad-project/openlane:latest"

# Run OpenLane in the container
docker run -it --rm \
    -v $(pwd):/work \
    -v $HOME/.volare/volare/sky130/versions/0fe599b2afb6708d281543108caf8310912f54af:/pdk \
    -e PDK_ROOT=/pdk \
    -w /work \
    -u $(id -u $USER):$(id -g $USER) \
    $IMAGE_NAME \
    flow.tcl -design openlane -c openlane/config.json
