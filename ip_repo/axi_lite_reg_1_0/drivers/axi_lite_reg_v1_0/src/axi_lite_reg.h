#ifndef AXI_LITE_REG_H
#define AXI_LITE_REG_H

#include "xil_types.h"
#include "xstatus.h"
#include "xil_io.h"

/* Two command offsets relative to the mapped XDMA user BAR.
 * Write bit 0 = 1 to issue a command. Reads return zero.
 * All other offsets in the 4 KiB register address space return SLVERR.
 * Software must use only these two command offsets.
 */
#define AXI_LITE_REG_START_OFFSET 0x00U
#define AXI_LITE_REG_STOP_OFFSET  0x04U

#define AXI_LITE_REG_mWriteReg(BaseAddress, RegOffset, Data) \
    Xil_Out32((UINTPTR)(BaseAddress) + (RegOffset), (u32)(Data))
#define AXI_LITE_REG_mReadReg(BaseAddress, RegOffset) \
    Xil_In32((UINTPTR)(BaseAddress) + (RegOffset))

/* Non-destructive check of the two zero-valued command reads.
 * This does not issue START or STOP or probe unmapped addresses.
 */
XStatus AXI_LITE_REG_Reg_SelfTest(void *baseaddr_p);

#endif
