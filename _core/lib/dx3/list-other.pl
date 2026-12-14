################## その他データ一覧 ##################
use strict;
use utf8;
use open ":utf8";

require $::core_dir . '/lib/list-other.pl';
require $::core_dir . '/lib/dx3/data-other.pl';

showOtherList([data::dx3_other::categories()], \&data::dx3_other::categoryName);

1;
