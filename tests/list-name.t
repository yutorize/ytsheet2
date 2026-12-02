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
my $quotedAka = '騎士“青”'.$longAka;
is(normalizeListName($name, $quotedAka, 108), $name, '引用符を含む長い二つ名を外す');
is(normalizeListName('“第二”'.$name, $quotedAka, 108), $name, '二つ名欄と名前の先頭にある二つ名を外す');
is(normalizeListName('“アリア”', $quotedAka, 108), '“アリア”', '引用符だけで囲まれた名前本体を残す');
is(normalizeListName($name, '騎士“青”', 108), '“騎士“青””'.$name, '上限内の二つ名は引用符を含んでいても残す');

my $longName = $name.('名' x 110);
is(normalizeListName($longName, '', 108), substr($longName, 0, 108).'..', '二つ名がない名前を先頭から切り詰める');
is(normalizeListName('名' x 105, '別', 108), '“別”'.('名' x 105), '上限ちょうどでは二つ名を残す');
is(normalizeListName('0', $longAka, 108), '0', '名前が0でも二つ名を外す');
is(normalizeListName('', $longAka, 108), '“'.('別' x 107).'..', '名前が空なら二つ名を切り詰める');

my $manualAka = "“$quotedAka”";
is(normalizeListName($manualAka.'　“第二”'.$name, undef, 108), $name, '手入力で連ねた二つ名と入れ子の引用符を扱う');
is(normalizeListName('“二つ名”'.$name, undef, 108), '“二つ名”'.$name, '上限内なら手入力の二つ名を残す');
is(normalizeListName($manualAka, undef, 108), substr($manualAka, 0, 108).'..', '手入力の二つ名だけならその部分を切り詰める');
my $unclosed = '“二つ名'.$longAka.$name;
is(normalizeListName($unclosed, undef, 108), substr($unclosed, 0, 108).'..', '閉じられていない引用符は名前の一部として扱う');

my @mount = (wrapper => ['【', '】']);
my $mountName = '名' x 104;
is(normalizeListName('“別”'.$mountName, undef, 108, @mount), "【$mountName】", '騎獣名は括弧込みの長さで判定する');
is(normalizeListName(' 騎獣 ', undef, 108, @mount), '【 騎獣 】', '騎獣名の括弧内の空白を残す');

my @unit = (normalize => sub { removeTags(removeRuby(unescapeTags($_[0]))) }, omitEllipsis => 1);
is(normalizeListName('　|部隊《ぶたい》　', undef, 108, @unit), '　部隊　', 'ユニット名のルビを除き前後の空白を残す');
is(normalizeListName($manualAka.('名' x 110), undef, 108, @unit), '名' x 108, 'ユニット名は二つ名を外して108文字で切り詰める');

done_testing;
