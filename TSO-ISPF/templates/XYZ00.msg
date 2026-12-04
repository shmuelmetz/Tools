XYZ000   'Saved'                     .ALARM=NO  .TYPE=NOTIFY
'&XYZDSN(&XYZMEM) was saved.'
XYZ001   'Invalid command'           .ALARM=YES .TYPE=WARNING
'&XYZCMD is not a valid command on this panel.'
XYZ002   'Duplicate key'             .ALARM=YES .TYPE=WARNING
'A row with key &XYZKEY is already in the table.'
XYZ003   'Service failed'            .ALARM=YES .TYPE=CRITICAL
'ISPF service &XYZSVC failed with return code &XYZRC..'
