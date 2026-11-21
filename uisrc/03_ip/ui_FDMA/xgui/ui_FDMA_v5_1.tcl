# Definitional proc to organize widgets for parameters.
proc init_gui { IPINST } {
  ipgui::add_param $IPINST -name "Component_Name"
  #Adding Page
  set Page_0 [ipgui::add_page $IPINST -name "Page 0"]
  ipgui::add_param $IPINST -name "M_AXI_ADDR_WIDTH" -parent ${Page_0}
  ipgui::add_param $IPINST -name "M_AXI_BUSRT_LEN" -parent ${Page_0}
  ipgui::add_param $IPINST -name "M_AXI_DATA_WIDTH" -parent ${Page_0}
  ipgui::add_param $IPINST -name "M_AXI_ID" -parent ${Page_0}
  ipgui::add_param $IPINST -name "M_AXI_ID_WIDTH" -parent ${Page_0}
  ipgui::add_param $IPINST -name "M_AXI_OUTSTANDING" -parent ${Page_0}


}

proc update_PARAM_VALUE.M_AXI_ADDR_WIDTH { PARAM_VALUE.M_AXI_ADDR_WIDTH } {
	# Procedure called to update M_AXI_ADDR_WIDTH when any of the dependent parameters in the arguments change
}

proc validate_PARAM_VALUE.M_AXI_ADDR_WIDTH { PARAM_VALUE.M_AXI_ADDR_WIDTH } {
	# Procedure called to validate M_AXI_ADDR_WIDTH
	return true
}

proc update_PARAM_VALUE.M_AXI_BUSRT_LEN { PARAM_VALUE.M_AXI_BUSRT_LEN } {
	# Procedure called to update M_AXI_BUSRT_LEN when any of the dependent parameters in the arguments change
}

proc validate_PARAM_VALUE.M_AXI_BUSRT_LEN { PARAM_VALUE.M_AXI_BUSRT_LEN } {
	# Procedure called to validate M_AXI_BUSRT_LEN
	return true
}

proc update_PARAM_VALUE.M_AXI_DATA_WIDTH { PARAM_VALUE.M_AXI_DATA_WIDTH } {
	# Procedure called to update M_AXI_DATA_WIDTH when any of the dependent parameters in the arguments change
}

proc validate_PARAM_VALUE.M_AXI_DATA_WIDTH { PARAM_VALUE.M_AXI_DATA_WIDTH } {
	# Procedure called to validate M_AXI_DATA_WIDTH
	return true
}

proc update_PARAM_VALUE.M_AXI_ID { PARAM_VALUE.M_AXI_ID } {
	# Procedure called to update M_AXI_ID when any of the dependent parameters in the arguments change
}

proc validate_PARAM_VALUE.M_AXI_ID { PARAM_VALUE.M_AXI_ID } {
	# Procedure called to validate M_AXI_ID
	return true
}

proc update_PARAM_VALUE.M_AXI_ID_WIDTH { PARAM_VALUE.M_AXI_ID_WIDTH } {
	# Procedure called to update M_AXI_ID_WIDTH when any of the dependent parameters in the arguments change
}

proc validate_PARAM_VALUE.M_AXI_ID_WIDTH { PARAM_VALUE.M_AXI_ID_WIDTH } {
	# Procedure called to validate M_AXI_ID_WIDTH
	return true
}

proc update_PARAM_VALUE.M_AXI_OUTSTANDING { PARAM_VALUE.M_AXI_OUTSTANDING } {
	# Procedure called to update M_AXI_OUTSTANDING when any of the dependent parameters in the arguments change
}

proc validate_PARAM_VALUE.M_AXI_OUTSTANDING { PARAM_VALUE.M_AXI_OUTSTANDING } {
	# Procedure called to validate M_AXI_OUTSTANDING
	return true
}


proc update_MODELPARAM_VALUE.M_AXI_ID_WIDTH { MODELPARAM_VALUE.M_AXI_ID_WIDTH PARAM_VALUE.M_AXI_ID_WIDTH } {
	# Procedure called to set VHDL generic/Verilog parameter value(s) based on TCL parameter value
	set_property value [get_property value ${PARAM_VALUE.M_AXI_ID_WIDTH}] ${MODELPARAM_VALUE.M_AXI_ID_WIDTH}
}

proc update_MODELPARAM_VALUE.M_AXI_ID { MODELPARAM_VALUE.M_AXI_ID PARAM_VALUE.M_AXI_ID } {
	# Procedure called to set VHDL generic/Verilog parameter value(s) based on TCL parameter value
	set_property value [get_property value ${PARAM_VALUE.M_AXI_ID}] ${MODELPARAM_VALUE.M_AXI_ID}
}

proc update_MODELPARAM_VALUE.M_AXI_ADDR_WIDTH { MODELPARAM_VALUE.M_AXI_ADDR_WIDTH PARAM_VALUE.M_AXI_ADDR_WIDTH } {
	# Procedure called to set VHDL generic/Verilog parameter value(s) based on TCL parameter value
	set_property value [get_property value ${PARAM_VALUE.M_AXI_ADDR_WIDTH}] ${MODELPARAM_VALUE.M_AXI_ADDR_WIDTH}
}

proc update_MODELPARAM_VALUE.M_AXI_DATA_WIDTH { MODELPARAM_VALUE.M_AXI_DATA_WIDTH PARAM_VALUE.M_AXI_DATA_WIDTH } {
	# Procedure called to set VHDL generic/Verilog parameter value(s) based on TCL parameter value
	set_property value [get_property value ${PARAM_VALUE.M_AXI_DATA_WIDTH}] ${MODELPARAM_VALUE.M_AXI_DATA_WIDTH}
}

proc update_MODELPARAM_VALUE.M_AXI_BUSRT_LEN { MODELPARAM_VALUE.M_AXI_BUSRT_LEN PARAM_VALUE.M_AXI_BUSRT_LEN } {
	# Procedure called to set VHDL generic/Verilog parameter value(s) based on TCL parameter value
	set_property value [get_property value ${PARAM_VALUE.M_AXI_BUSRT_LEN}] ${MODELPARAM_VALUE.M_AXI_BUSRT_LEN}
}

proc update_MODELPARAM_VALUE.M_AXI_OUTSTANDING { MODELPARAM_VALUE.M_AXI_OUTSTANDING PARAM_VALUE.M_AXI_OUTSTANDING } {
	# Procedure called to set VHDL generic/Verilog parameter value(s) based on TCL parameter value
	set_property value [get_property value ${PARAM_VALUE.M_AXI_OUTSTANDING}] ${MODELPARAM_VALUE.M_AXI_OUTSTANDING}
}

