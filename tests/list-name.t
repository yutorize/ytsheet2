use strict;
use warnings;
use utf8;
use Test::More;
use FindBin;

binmode Test::More->builder->output, ':encoding(UTF-8)';
binmode Test::More->builder->failure_output, ':encoding(UTF-8)';
plan skip_all => 'CGI::Cookie is required' unless eval { require CGI::Cookie; 1 };

require "$FindBin::Bin/../_core/lib/subroutine.pl";

my $name = 'アリア“第三”世';
my $longAka = '別' x 110;
is(normalizeListName($name, $longAka, 108), $name, '名前の途中の引用符は残す');
is(normalizeListName('“第二”'.$name, $longAka, 108), $name, '連続した二つ名をすべて外す');
is(normalizeListName('　“第二”　'.$name, $longAka, 108), $name, '二つ名の間の空白も取り除く');

my $longName = $name.('名' x 110);
is(normalizeListName($longName, '', 108), substr($longName, 0, 108).'..', '二つ名がない名前を先頭から切り詰める');
is(normalizeListName('名' x 105, '別', 108), '“別”'.('名' x 105), '上限ちょうどでは二つ名を残す');
is(normalizeListName('0', $longAka, 108), '0', '名前が0でも二つ名を外す');
is(normalizeListName('', $longAka, 108), '“'.('別' x 107).'..', '名前が空なら二つ名を切り詰める');

done_testing;
