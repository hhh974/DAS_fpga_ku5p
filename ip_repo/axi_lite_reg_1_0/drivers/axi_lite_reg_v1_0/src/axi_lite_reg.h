#ifndef AXI_LITE_REG_H
#define AXI_LITE_REG_H

#include "xil_types.h"
#include "xstatus.h"
#include "xil_io.h"

/* Byte offsets relative to the mapped XDMA user BAR.
 * START/STOP: write bit 0 = 1; reads return zero.
 * Configure only while stopped. Length/mode changes also require all old frames ACKed.
 * Raw samples are signed 16-bit, with the DDR stride rounded up to 32 bytes.
 */
#define AXI_LITE_REG_START_OFFSET 0x00U
#define AXI_LITE_REG_STOP_OFFSET  0x04U
#define AXI_LITE_REG_WINDOW_SAMPLES_OFFSET 0x08U
#define AXI_LITE_REG_TRIGGER_DELAY_OFFSET  0x0CU
#define AXI_LITE_REG_STATUS_OFFSET         0x10U
#define AXI_LITE_REG_DATA_MODE_OFFSET      0x14U
#define AXI_LITE_REG_DATA_MODE_POLAR       0U
#define AXI_LITE_REG_DATA_MODE_RAW_ADC     1U
#define AXI_LITE_REG_STATUS_RAW_ADC_MASK   (1U << 14)

#define AXI_LITE_REG_mWriteReg(BaseAddress, RegOffset, Data) \
    Xil_Out32((UINTPTR)(BaseAddress) + (RegOffset), (u32)(Data))
#define AXI_LITE_REG_mReadReg(BaseAddress, RegOffset) \
    Xil_In32((UINTPTR)(BaseAddress) + (RegOffset))

/* Non-destructive check of the two zero-valued command reads.
 * This does not issue START or STOP or probe unmapped addresses.
 */
XStatus AXI_LITE_REG_Reg_SelfTest(void *baseaddr_p);

#endif
