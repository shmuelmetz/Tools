LGNM000  'Screen table saved'        .ALARM=NO  .TYPE=NOTIFY
'Table LGNSCRT saved; the screens will be created the next time ISPF starts.'
LGNM001  'Invalid command'           .ALARM=YES .TYPE=WARNING
'&LGCMD is not a valid command here.  Primary commands: ADD, CANCEL.'
LGNM002  'Duplicate screen name'     .ALARM=YES .TYPE=WARNING
'Screen &LSNAME is already in the table.'
LGNM003  'Screen name not allowed'   .ALARM=YES .TYPE=WARNING
'A screen name must be 2 to 8 characters and cannot be NEXT, PREV or LIST.'
LGNM004  'Data set not found'        .ALARM=NO  .TYPE=NOTIFY
'&LGDSN (&LGFLD) does not exist or is not cataloged; the row was saved anyway.'
LGNM005  'Mixed record formats'      .ALARM=YES .TYPE=WARNING
'&LGDSN is &LGRECFM, &LGFLD starts with &LGRECF1..  One ddname, one format.'
LGNM006  'Table service failed'      .ALARM=YES .TYPE=CRITICAL
'&LGSVC for table LGNSCRT failed with return code &LGRC..'
LGNM007  'No such screen'            .ALARM=YES .TYPE=WARNING
'Screen &LSNAME is not in table LGNSCRT.  Run LGNTAB to define it.'
LGNM008  'Library not used'          .ALARM=YES .TYPE=WARNING
'&LGDSN (&LGFLD) is &LGRECFM, unlike &LGRECF1; it was left out of this screen.'
