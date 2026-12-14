################## その他データ一覧 ##################
use strict;
use utf8;
use open ":utf8";

require $::core_dir . '/lib/list-other.pl';
require $::core_dir . '/lib/ar2e/data-other.pl';

showOtherList([data::ar2e_other::categories()], \&data::ar2e_other::categoryName);

1;
