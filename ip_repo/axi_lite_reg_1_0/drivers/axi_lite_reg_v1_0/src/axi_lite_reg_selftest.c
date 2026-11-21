#include "axi_lite_reg.h"

XStatus AXI_LITE_REG_Reg_SelfTest(void *baseaddr_p)
{
    UINTPTR baseaddr = (UINTPTR)baseaddr_p;
    if (AXI_LITE_REG_mReadReg(baseaddr, AXI_LITE_REG_START_OFFSET) != 0U ||
        AXI_LITE_REG_mReadReg(baseaddr, AXI_LITE_REG_STOP_OFFSET) != 0U)
        return XST_FAILURE;
    return XST_SUCCESS;
}
