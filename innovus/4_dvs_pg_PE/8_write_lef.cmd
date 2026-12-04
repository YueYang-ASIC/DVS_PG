write_lef_abstract PE_RS.lef \
    -stripePin \
    -PGpinLayers {metal10} \
    -noCutObs \
    -specifyTopLayer metal9

# Rename MACRO from the session design name ("top" or "PE") to PE_RS
set lef_in  [open PE_RS.lef r]
set lef_txt [read $lef_in]
close $lef_in
set lef_txt [string map {"MACRO top\n" "MACRO PE_RS\n" "END top\n" "END PE_RS\n" "MACRO PE\n" "MACRO PE_RS\n" "FOREIGN PE " "FOREIGN PE_RS " "END PE\n" "END PE_RS\n"} $lef_txt]
set lef_out [open PE_RS.lef w]
puts -nonewline $lef_out $lef_txt
close $lef_out
 