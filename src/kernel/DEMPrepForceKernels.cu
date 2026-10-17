// DEM force computation related custom kernels
#include <DEM/Defines.h>
#include <DEMHelperKernels.cuh>
_kernelIncludes_;
// #1646 O1: owner orientation is stored as oriQStore_t (double). A JIT tree whose Defines.h does not match the
// binary would read every quaternion wrongly, so the stored width is checked against the binary's.
static_assert(sizeof(*(((deme::DEMDataDT*)0)->oriQw)) == _oriQBytes_, "DEMDataDT orientation width differs from the binary");

inline __device__ void cleanUpContactForces(size_t thisContact,
                                            deme::DEMSimParams* simParams,
                                            deme::DEMDataDT* granData) {
    const float3 zeros = make_float3(0, 0, 0);
    granData->contactForces[thisContact] = zeros;
    granData->contactTorque_convToForce[thisContact] = zeros;
}

inline __device__ void cleanUpAcc(size_t thisClump, deme::DEMSimParams* simParams, deme::DEMDataDT* granData) {
    // If should not clear acc arrays, then just mark it to be clear in the next ts
    if (granData->accSpecified[thisClump]) {
        granData->accSpecified[thisClump] = 0;
    } else {
        granData->aX[thisClump] = 0;
        granData->aY[thisClump] = 0;
        granData->aZ[thisClump] = 0;
    }
    if (granData->angAccSpecified[thisClump]) {
        granData->angAccSpecified[thisClump] = 0;
    } else {
        granData->alphaX[thisClump] = 0;
        granData->alphaY[thisClump] = 0;
        granData->alphaZ[thisClump] = 0;
    }
}

// READBACK_POSE_SNAPSHOT_1913: the host refuses to build this file without this marker, and substitutes the size of
// the DEMDataDT it was compiled with. A mismatch means the installed Defines.h and the DEME binary disagree on the
// struct that both sides index into.
static_assert(sizeof(deme::DEMDataDT) == _dtStructSize_,
              "DEMDataDT layout differs between the installed Defines.h and the DEME binary; reinstall both together");

// Record the pose this step's forces are about to be computed from (#1913). Nothing moves an owner between here and
// the force kernel, and the contact readbacks rebuild points, normals and torques from this copy after the step.
inline __device__ void snapshotReadbackPose(size_t thisOwner, deme::DEMDataDT* granData) {
    granData->prevVoxelID[thisOwner] = granData->voxelID[thisOwner];
    granData->prevLocX[thisOwner] = granData->locX[thisOwner];
    granData->prevLocY[thisOwner] = granData->locY[thisOwner];
    granData->prevLocZ[thisOwner] = granData->locZ[thisOwner];
    granData->prevOriQw[thisOwner] = granData->oriQw[thisOwner];
    granData->prevOriQx[thisOwner] = granData->oriQx[thisOwner];
    granData->prevOriQy[thisOwner] = granData->oriQy[thisOwner];
    granData->prevOriQz[thisOwner] = granData->oriQz[thisOwner];
}

__global__ void prepareAccArrays(deme::DEMSimParams* simParams, deme::DEMDataDT* granData) {
    size_t myID = blockIdx.x * blockDim.x + threadIdx.x;
    if (myID < simParams->nOwnerBodies) {
        cleanUpAcc(myID, simParams, granData);
        snapshotReadbackPose(myID, granData);
    }
}

__global__ void prepareForceArrays(deme::DEMSimParams* simParams, deme::DEMDataDT* granData, size_t nContactPairs) {
    size_t myID = blockIdx.x * blockDim.x + threadIdx.x;
    if (myID < nContactPairs) {
        cleanUpContactForces(myID, simParams, granData);
    }
}

__global__ void rearrangeContactWildcards(deme::DEMDataDT* granData,
                                          float* newWildcards,
                                          deme::notStupidBool_t* sentry,
                                          unsigned int nWildcards,
                                          size_t nContactPairs) {
    size_t myID = blockIdx.x * blockDim.x + threadIdx.x;
    if (myID < nContactPairs) {
        deme::contactPairs_t map_from = granData->contactMapping[myID];
        if (map_from == deme::NULL_MAPPING_PARTNER) {
            // If it is a NULL ID then kT says this contact is new. Initialize all wildcard arrays.
            for (size_t i = 0; i < nWildcards; i++) {
                newWildcards[nContactPairs * i + myID] = 0;
            }
        } else {
            // Not a new contact, need to map it from somewhere in the old history array
            for (size_t i = 0; i < nWildcards; i++) {
                newWildcards[nContactPairs * i + myID] = granData->contactWildcards[i][map_from];
            }
            // This sentry trys to make sure that all `alive' contacts got mapped to some place
            sentry[map_from] = 0;
        }
    }
}

__global__ void markAliveContacts(float* wildcard, deme::notStupidBool_t* sentry, size_t nContactPairs) {
    size_t myID = blockIdx.x * blockDim.x + threadIdx.x;
    if (myID < nContactPairs) {
        float myEntry = abs(wildcard[myID]);
        // If this is alive then mark it
        if (myEntry > DEME_TINY_FLOAT) {
            sentry[myID] = 1;
        } else {
            sentry[myID] = 0;
        }
    }
}
