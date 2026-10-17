// DEM integration related custom kernels
#include <DEMHelperKernels.cuh>
#include <DEM/Defines.h>
_kernelIncludes_;
// #1646 O1: owner orientation is stored as oriQStore_t (double). A JIT tree whose Defines.h does not match the
// binary would read every quaternion wrongly, so the stored width is checked against the binary's.
static_assert(sizeof(*(((deme::DEMDataDT*)0)->oriQw)) == _oriQBytes_, "DEMDataDT orientation width differs from the binary");

// EXT_FORCE_E2_1681: the host refuses to build this file without this marker. Mass and MOI tables are needed at file
// scope for the persistent external force and torque (#1681 E2).
_massDefs_;
_moiDefs_;

// FP64_ORI_1646: the host refuses to build this file without this marker. Owner orientation is stored as double
// (oriQStore_t) and the quaternion step below runs in double.
// FP64_VEL_1646: the host refuses to build this file without this marker. Owner velocity and angular velocity are
// vel_t (double) arrays, and the update below runs in double. The asserts catch a JIT tree whose Defines.h does not
// match the binary (a stale float tree would read every velocity, and every simParams field after G, wrongly).
static_assert(sizeof(*(((deme::DEMDataDT*)0)->vX)) == _velBytes_, "DEMDataDT velocity width differs from the binary");
static_assert(sizeof(deme::DEMSimParams) == _simParamsBytes_, "DEMSimParams layout differs from the binary");

// Apply presecibed velocity and report whether the `true' physics should be skipped, rather than added on top of
// that
template <typename T1, typename T2, typename T3, typename T4>
inline __device__ void applyPrescribedVel(bool& LinVelXPrescribed,
                                          bool& LinVelYPrescribed,
                                          bool& LinVelZPrescribed,
                                          bool& RotVelXPrescribed,
                                          bool& RotVelYPrescribed,
                                          bool& RotVelZPrescribed,
                                          T1& vX,
                                          T1& vY,
                                          T1& vZ,
                                          T2& omgBarX,
                                          T2& omgBarY,
                                          T2& omgBarZ,
                                          T3 X,
                                          T3 Y,
                                          T3 Z,
                                          T4 oriQw,
                                          T4 oriQx,
                                          T4 oriQy,
                                          T4 oriQz,
                                          deme::bodyID_t ownerID,
                                          const deme::family_t& family,
                                          const float& t) {
    switch (family) {
        _velPrescriptionStrategy_;
        default:
            // Default can just do nothing
            return;
    }
}

// Apply presecibed location and report whether the `true' physics should be skipped, rather than added on top of that
template <typename T1, typename T2, typename T3, typename T4>
inline __device__ void applyPrescribedPos(bool& LinXPrescribed,
                                          bool& LinYPrescribed,
                                          bool& LinZPrescribed,
                                          bool& RotPrescribed,
                                          T1& X,
                                          T1& Y,
                                          T1& Z,
                                          T2& oriQw,
                                          T2& oriQx,
                                          T2& oriQy,
                                          T2& oriQz,
                                          T3 vX,
                                          T3 vY,
                                          T3 vZ,
                                          T4 omgBarX,
                                          T4 omgBarY,
                                          T4 omgBarZ,
                                          deme::bodyID_t ownerID,
                                          const deme::family_t& family,
                                          const float& t) {
    switch (family) {
        _posPrescriptionStrategy_;
        default:
            // Default can just do nothing
            return;
    }
}

// Apply extra accelerations for family numbers
template <typename T1, typename T2, typename T3, typename T4, typename T5, typename T6>
inline __device__ void applyAddedAcceleration(T1& accX,
                                              T1& accY,
                                              T1& accZ,
                                              T2& angAccX,
                                              T2& angAccY,
                                              T2& angAccZ,
                                              T3 X,
                                              T3 Y,
                                              T3 Z,
                                              T4 oriQw,
                                              T4 oriQx,
                                              T4 oriQy,
                                              T4 oriQz,
                                              T5 vX,
                                              T5 vY,
                                              T5 vZ,
                                              T6 omgBarX,
                                              T6 omgBarY,
                                              T6 omgBarZ,
                                              deme::bodyID_t ownerID,
                                              const deme::family_t& family,
                                              const float& t) {
    switch (family) {
        _accPrescriptionStrategy_;
        default:
            return;
    }
}

inline __device__ void integrateVelPos(deme::bodyID_t ownerID,
                                       deme::DEMSimParams* simParams,
                                       deme::DEMDataDT* granData,
                                       double3& v,
                                       double3& omgBar,
                                       double h,
                                       double t) {
    // Acquisition phase...
    deme::family_t family_code = granData->familyID[ownerID];
    bool LinVelXPrescribed = false, LinVelYPrescribed = false, LinVelZPrescribed = false, RotVelXPrescribed = false,
         RotVelYPrescribed = false, RotVelZPrescribed = false;
    bool LinXPrescribed = false, LinYPrescribed = false, LinZPrescribed = false, RotPrescribed = false;
    double X, Y, Z;
    // Keep tab of the old... we'll need that
    double3 old_v = make_double3(granData->vX[ownerID], granData->vY[ownerID], granData->vZ[ownerID]);
    double3 old_omgBar =
        make_double3(granData->omgBarX[ownerID], granData->omgBarY[ownerID], granData->omgBarZ[ownerID]);

    {
        // Now XYZ gets the old position. We can write them directly back, then it is equivalent to being LinPrescribed.
        voxelIDToPosition<double, deme::voxelID_t, deme::subVoxelPos_t>(
            X, Y, Z, granData->voxelID[ownerID], granData->locX[ownerID], granData->locY[ownerID],
            granData->locZ[ownerID], _nvXp2_, _nvYp2_, _voxelSize_, _l_);
        // Do this and we get the `true' pos... Needed for prescription
        X += (double)simParams->LBFX;
        Y += (double)simParams->LBFY;
        Z += (double)simParams->LBFZ;

        // The user may directly change v and omgBar info in global memory in applyPrescribedVel (XYZ and oriQ in this
        // call are read-only)
        applyPrescribedVel(LinVelXPrescribed, LinVelYPrescribed, LinVelZPrescribed, RotVelXPrescribed,
                           RotVelYPrescribed, RotVelZPrescribed, granData->vX[ownerID], granData->vY[ownerID],
                           granData->vZ[ownerID], granData->omgBarX[ownerID], granData->omgBarY[ownerID],
                           granData->omgBarZ[ownerID], X, Y, Z, granData->oriQw[ownerID], granData->oriQx[ownerID],
                           granData->oriQy[ownerID], granData->oriQz[ownerID], ownerID, family_code, (float)t);
        // The user may directly change oriQ info (vX and omgBar in this call are read-only)
        applyPrescribedPos(LinXPrescribed, LinYPrescribed, LinZPrescribed, RotPrescribed, X, Y, Z,
                           granData->oriQw[ownerID], granData->oriQx[ownerID], granData->oriQy[ownerID],
                           granData->oriQz[ownerID], granData->vX[ownerID], granData->vY[ownerID],
                           granData->vZ[ownerID], granData->omgBarX[ownerID], granData->omgBarY[ownerID],
                           granData->omgBarZ[ownerID], ownerID, family_code, (float)t);
    }

    // Operation phase...

    {
        // User's addition of accelerations won't affect acc arrays in global memory; that is, if the user query the
        // contact acceleration, still they don't get the part they applied in this acc prescription
        // #1646: the velocity increment is accumulated in double; the contact, external and added accelerations are
        // recomputed every step, so they stay float and are widened here.
        double3 v_update = make_double3(0, 0, 0), omgBar_update = make_double3(0, 0, 0);
        float3 extra_acc = make_float3(0, 0, 0), extra_angAcc = make_float3(0, 0, 0);
        applyAddedAcceleration(extra_acc.x, extra_acc.y, extra_acc.z, extra_angAcc.x, extra_angAcc.y, extra_angAcc.z, X,
                               Y, Z, granData->oriQw[ownerID], granData->oriQx[ownerID], granData->oriQy[ownerID],
                               granData->oriQz[ownerID], granData->vX[ownerID], granData->vY[ownerID],
                               granData->vZ[ownerID], granData->omgBarX[ownerID], granData->omgBarY[ownerID],
                               granData->omgBarZ[ownerID], ownerID, family_code, (float)t);

        // Cundall local (non-viscous) damping, ported from GeoTaichi's cundall_damp1st
        // (EngineKernel.py:29-33): rescales the just-computed velocity INCREMENT by
        // (1 - damp*sgn(v_update*old_v)) before it is added to the persisted velocity,
        // so the damped value -- not just this step's position update -- is what next
        // step's old_v reads. Must run HERE, before the granData-> writes below: doing
        // it later, at the per-scheme velocity substitution site further down this
        // function, would only affect this step's local v/omgBar, never the persisted
        // state (#1716 Phase B N3, found CRITICAL in review). The six damping keys
        // below expand to nothing at damp=0 (frozen in Python,
        // DEMSolver::equipLocalDamping), so every existing scene is byte-identical
        // unless it opts in. NOTE: do not spell out any JIT substitution key verbatim
        // in a comment anywhere in this file -- the substitution is a naive textual
        // replace over the whole template, so a key mentioned in prose gets replaced
        // too, and the surrounding comment silently stops being a comment.
        // Persistent external force and torque, world frame (#1681 E2). Mass and MOI are read only for an owner that
        // carries a nonzero value, so a mass-less owner with none never divides by zero, and an owner with none adds
        // exact zeros. The torque is rotated to the body frame with the conjugate quaternion, as the contact torque is.
        float3 fe = make_float3(0, 0, 0), te = make_float3(0, 0, 0);
        {
            const deme::bodyID_t myOwner = ownerID;
            const float efx = granData->extFX[ownerID];
            const float efy = granData->extFY[ownerID];
            const float efz = granData->extFZ[ownerID];
            if (efx != 0.f || efy != 0.f || efz != 0.f) {
                float myMass;
                _massAcqStrat_;
                fe = make_float3(efx / myMass, efy / myMass, efz / myMass);
            }
            float etx = granData->extTX[ownerID];
            float ety = granData->extTY[ownerID];
            float etz = granData->extTZ[ownerID];
            if (etx != 0.f || ety != 0.f || etz != 0.f) {
                float3 myMOI;
                _moiAcqStrat_;
                applyOriQToVector3<float, deme::oriQ_t>(etx, ety, etz, granData->oriQw[ownerID],
                                                        -granData->oriQx[ownerID], -granData->oriQy[ownerID],
                                                        -granData->oriQz[ownerID]);
                te = make_float3(etx / myMOI.x, ety / myMOI.y, etz / myMOI.z);
            }
        }

        if (!LinVelXPrescribed) {
            v_update.x = ((double)granData->aX[ownerID] + (double)fe.x + (double)extra_acc.x + simParams->Gx) * h;
            _localDampingVX_;
            granData->vX[ownerID] += v_update.x;
        } else {
            old_v.x = granData->vX[ownerID];
        }
        if (!LinVelYPrescribed) {
            v_update.y = ((double)granData->aY[ownerID] + (double)fe.y + (double)extra_acc.y + simParams->Gy) * h;
            _localDampingVY_;
            granData->vY[ownerID] += v_update.y;
        } else {
            old_v.y = granData->vY[ownerID];
        }
        if (!LinVelZPrescribed) {
            v_update.z = ((double)granData->aZ[ownerID] + (double)fe.z + (double)extra_acc.z + simParams->Gz) * h;
            _localDampingVZ_;
            granData->vZ[ownerID] += v_update.z;
        } else {
            old_v.z = granData->vZ[ownerID];
        }

        if (!RotVelXPrescribed) {
            omgBar_update.x = ((double)granData->alphaX[ownerID] + (double)te.x + (double)extra_angAcc.x) * h;
            _localDampingOX_;
            granData->omgBarX[ownerID] += omgBar_update.x;
        } else {
            old_omgBar.x = granData->omgBarX[ownerID];
        }
        if (!RotVelYPrescribed) {
            omgBar_update.y = ((double)granData->alphaY[ownerID] + (double)te.y + (double)extra_angAcc.y) * h;
            _localDampingOY_;
            granData->omgBarY[ownerID] += omgBar_update.y;
        } else {
            old_omgBar.y = granData->omgBarY[ownerID];
        }
        if (!RotVelZPrescribed) {
            omgBar_update.z = ((double)granData->alphaZ[ownerID] + (double)te.z + (double)extra_angAcc.z) * h;
            _localDampingOZ_;
            granData->omgBarZ[ownerID] += omgBar_update.z;
        } else {
            old_omgBar.z = granData->omgBarZ[ownerID];
        }

        // We need to set v and omgBar, and they will be used in position/quaternion update
        _integrationVelocityPassOnStrategy_;
    }

    // With v and omgBar. update pos now...
    {
        if (!LinXPrescribed) {
            // Impllicitly, pos integration strategy is here
            X += v.x * h;
        }
        if (!LinYPrescribed) {
            Y += v.y * h;
        }
        if (!LinZPrescribed) {
            Z += v.z * h;
        }
        // Undo the influence of LBF...
        X -= (double)simParams->LBFX;
        Y -= (double)simParams->LBFY;
        Z -= (double)simParams->LBFZ;
        positionToVoxelID<deme::voxelID_t, deme::subVoxelPos_t, double>(
            granData->voxelID[ownerID], granData->locX[ownerID], granData->locY[ownerID], granData->locZ[ownerID], X, Y,
            Z, _nvXp2_, _nvYp2_, _voxelSize_, _l_);

        if (!RotPrescribed) {
            // Then integrate the quaternion
            // 1st Taylor series multiplier. First use it to record delta rotation...
            // Refer to
            // https://stackoverflow.com/questions/24197182/efficient-quaternion-angular-velocity/24201879#24201879
            // #1646 O1 (FP64_ORI_1646): the stored quaternion is double and the whole step runs in four double
            // scalars -- the half-angle increment, the product and the norm. No float4 local and no `/=` (the double4
            // overload of `/=` divides by a float).
            const double hax = 0.5 * h * omgBar.x, hay = 0.5 * h * omgBar.y, haz = 0.5 * h * omgBar.z;
            double qw, qx, qy, qz;
            // Note: Yes it is Quat * deltaRot, not the other way around. The operands are taken by value.
            HamiltonProduct(qw, qx, qy, qz, (double)granData->oriQw[ownerID], (double)granData->oriQx[ownerID],
                            (double)granData->oriQy[ownerID], (double)granData->oriQz[ownerID], 1.0, hax, hay, haz);
            // Normalizing it is essential. Note even if you use an exp map to update quaternion, you still need to
            // normalize.
            const double qn = sqrt(qw * qw + qx * qx + qy * qy + qz * qz);
            granData->oriQw[ownerID] = qw / qn;
            granData->oriQx[ownerID] = qx / qn;
            granData->oriQy[ownerID] = qy / qn;
            granData->oriQz[ownerID] = qz / qn;
        }
    }
}

// inline __device__ void locateNewVoxel(deme::voxelID_t& voxel, int64_t& locX_tmp, int64_t& locY_tmp, int64_t&
// locZ_tmp) {
//     deme::voxelID_t voxelX;
//     deme::voxelID_t voxelY;
//     deme::voxelID_t voxelZ;
//     IDChopper<deme::voxelID_t, deme::voxelID_t>(voxelX, voxelY, voxelZ, voxel, _nvXp2_, _nvYp2_);

//     // MAX_SUBVOXEL is int64 and large enough to handle VOXEL_RES_POWER2 == 16 or 32
//     voxelX += div_floor<int64_t, int64_t>(locX_tmp, deme::MAX_SUBVOXEL);
//     voxelY += div_floor<int64_t, int64_t>(locY_tmp, deme::MAX_SUBVOXEL);
//     voxelZ += div_floor<int64_t, int64_t>(locZ_tmp, deme::MAX_SUBVOXEL);
//     locX_tmp = mod_floor<int64_t, int64_t>(locX_tmp, deme::MAX_SUBVOXEL);
//     locY_tmp = mod_floor<int64_t, int64_t>(locY_tmp, deme::MAX_SUBVOXEL);
//     locZ_tmp = mod_floor<int64_t, int64_t>(locZ_tmp, deme::MAX_SUBVOXEL);

//     IDPacker<deme::voxelID_t, deme::voxelID_t>(voxel, voxelX, voxelY, voxelZ, _nvXp2_, _nvYp2_);
// }

// #1646: the double-precision update plus user prescription code can need more registers than a 1024-thread block
// allows (65536 / 1024 = 64), and then the launch fails with CUDA_ERROR_LAUNCH_OUT_OF_RESOURCES. The bound makes the
// compiler cap the registers (spilling if needed) for the block size the host launches with.
__global__ void __launch_bounds__(DEME_NUM_BODIES_PER_BLOCK)
    integrateOwners(deme::DEMSimParams* simParams, deme::DEMDataDT* granData) {
    deme::bodyID_t ownerID = blockIdx.x * blockDim.x + threadIdx.x;
    if (ownerID < simParams->nOwnerBodies) {
        // These 2 quantities mean the velocity and ang vel used for updating position/quaternion for this step.
        // Depending on the integration scheme in use, they can be different.
        double3 v, omgBar;
        integrateVelPos(ownerID, simParams, granData, v, omgBar, simParams->h, simParams->timeElapsed);
    }
}
