# Minimal constraints to define a clock to suppress Critical Warnings from the implementation 
create_clock -name {clock} -period 3.2 [get_ports {clock}]
set_property PACKAGE_PIN AB21 [get_ports {clock}]