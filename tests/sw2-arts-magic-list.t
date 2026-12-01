use strict;
use warnings;
use utf8;
use Test::More;
use FindBin;

binmode Test::More->builder->output, ':encoding(UTF-8)';
binmode Test::More->builder->failure_output, ':encoding(UTF-8)';
plan skip_all => 'CGI::Cookie is required' unless eval { require CGI::Cookie; 1 };

our $core_dir = "$FindBin::Bin/../_core";
require "$core_dir/lib/subroutine.pl";
require "$core_dir/lib/sw2/subroutine-sw2.pl";

sub list_levels {
  my %data = (magicClass => '真語魔法', @_);
  my (undef, undef, @levels) = splitMagicListSubcategory(magicListSubcategory(\%data));
  return \@levels;
}

my %multiple = (
  magicNum => 3,
  magicLevel => '10 ～ 15',
  magic2_magicLevel => '20',
  magic3_magicLevel => 'あいうえおかきく',
);
is_deeply(list_levels(%multiple), ['10～20', 'あいうえおか..'], '範囲を先に集計し、自由記入を短縮する');
is_deeply(list_levels(%multiple, forbidden => 'all'), ['10～20'], '秘匿時にも数値範囲を集計する');
is_deeply(list_levels(magicLevel => '１０ ～ １５'), ['１０ ～ １５'], '単体の範囲は入力時の表記を保持する');
is_deeply(
  list_levels(magicNum => 2, magicLevel => '099999999999999999999', magic2_magicLevel => '100000000000000000000'),
  ['99999999999999999999～100000000000000000000'],
  '桁数の多い数値も丸めずに範囲を集計する',
);

done_testing;
