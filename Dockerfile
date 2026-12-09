# superquadric-grasping (Vezzani, Pattacini, Natale, ICRA 2017) - replication image
#
# Ubuntu 16.04 + the iCub software stack built from source at versions contemporary to the
# repository snapshot (April 2017):
#   YARP v2.3.68 (Nov 2016), icub-main v1.6.0 (Nov 2016, incl. iKin/ctrlLib/actionPrimitives,
#   iCub_SIM), icub-contrib-common 1fb939d (Jan 2017), IPOPT 3.11.9 + OpenCV 2.4.9 from xenial.
# IOL and superquadric-model are only needed for the online (real robot / camera) pipeline and
# are not built: the module is run offline with the object superquadric given in the config.
#
# Build:
#   docker build --progress=plain -t osrr/jontromanab__superquadric-grasping:demo .
# Run the headless demo (offline pose computation + benchmark on the 41 logged trials):
#   docker run --rm --cpus=3 --name osrr_sqgrasp osrr/jontromanab__superquadric-grasping:demo
# Results are also written to /out (mount with -v <out>:/out).
# Optional: -e SIM=1 also tries the grasp in iCub_SIM under Xvfb (see docker/run_sim.sh).

FROM ubuntu:16.04

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update && apt-get install -y --no-install-recommends \
        build-essential cmake git ca-certificates pkg-config \
        libace-dev libgsl0-dev libeigen3-dev libtinyxml-dev libedit-dev libsqlite3-dev \
        coinor-libipopt-dev libopencv-dev \
        libode-dev libsdl1.2-dev freeglut3-dev libglew-dev \
        xvfb mesa-utils libgl1-mesa-dri python3 \
    && rm -rf /var/lib/apt/lists/*

ARG JOBS=3
WORKDIR /opt/src

# YARP 2.3.68 (math library needed by iKin)
RUN git clone -b v2.3.68 --depth 1 https://github.com/robotology/yarp.git && \
    mkdir yarp/build && cd yarp/build && \
    cmake .. -DCMAKE_BUILD_TYPE=Release -DCREATE_LIB_MATH=ON -DCREATE_GUIS=OFF \
        -DCREATE_DEVICE_LIBRARY_MODULES=ON -DCREATE_OPTIONAL_CARRIERS=ON
RUN cd yarp/build && make -j${JOBS} && make install && ldconfig

# icub-main's FindIPOPT resolves blas/lapack/gfortran from ipopt.pc: needs the dev links
RUN apt-get update && apt-get install -y --no-install-recommends libblas-dev liblapack-dev gfortran \
    && rm -rf /var/lib/apt/lists/*

# icub-main 1.6.0 (iKin with IPOPT, ctrlLib, perceptiveModels, actionPrimitives, iCub_SIM)
RUN git clone -b v1.6.0 --depth 1 https://github.com/robotology/icub-main.git && \
    mkdir icub-main/build && cd icub-main/build && \
    cmake .. -DCMAKE_BUILD_TYPE=Release -DENABLE_icubmod_cartesiancontrollerserver=ON \
        -DENABLE_icubmod_cartesiancontrollerclient=ON -DENABLE_icubmod_gazecontrollerclient=ON \
        -DICUB_USE_IPOPT=ON -DICUB_USE_ODE=ON -DICUB_USE_SDL=ON -DICUB_USE_GLUT=ON \
        -DICUB_SHARED_LIBRARY=ON && \
    make -j${JOBS} && make install && ldconfig

# icub-contrib-common (CMake helpers used by the repository)
RUN git clone https://github.com/robotology/icub-contrib-common.git && \
    cd icub-contrib-common && git checkout 1fb939d && mkdir build && cd build && \
    cmake .. && make install

ENV YARP_DATA_DIRS=/usr/local/share/yarp:/usr/local/share/iCub:/usr/local/share/ICUBcontrib \
    YARP_COLORED_OUTPUT=0

# The repository itself (unmodified)
COPY CMakeLists.txt /opt/superquadric-grasping/
COPY src /opt/superquadric-grasping/src
COPY app /opt/superquadric-grasping/app
COPY output /opt/superquadric-grasping/output
# 1st attempt exactly as documented (kept as a log): fails with
#   IpSmartPtr.hpp:18: #error "don't have header file for stddef"
# because CMakeLists.txt glues ${YARP_DEFINES}${IPOPT_DEFINITIONS} into one token, so the
# -DHAVE_CSTDDEF from FindIPOPT never reaches the compiler (same main.cpp.o failure as in 2018).
# Fix without touching the sources: pass -DHAVE_CSTDDEF ourselves.
RUN mkdir /opt/superquadric-grasping/build_plain && cd /opt/superquadric-grasping/build_plain && \
    (cmake .. && make VERBOSE=1) > /opt/build_module_plain.log 2>&1; \
    grep -m3 -E "error|DEFINITIONS" /opt/build_module_plain.log; \
    grep -m1 -o -- "-D[^ ]*IPOPT[^ ]*\|-DHAVE_CSTDDEF[^ ]*" /opt/build_module_plain.log; \
    rm -rf /opt/superquadric-grasping/build_plain
RUN mkdir /opt/superquadric-grasping/build && cd /opt/superquadric-grasping/build && \
    cmake .. -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_FLAGS="-DHAVE_CSTDDEF" && \
    make -j${JOBS} 2>&1 | tee /opt/build_module.log && test -x bin/superquadric-grasping && make install

# Offline benchmark driver: includes the unmodified src/computePose.cpp
COPY docker /opt/docker
RUN cd /opt/docker/bench && mkdir build && cd build && cmake .. -DCMAKE_BUILD_TYPE=Release && make

WORKDIR /opt/docker
CMD ["bash", "/opt/docker/run_demo.sh"]
