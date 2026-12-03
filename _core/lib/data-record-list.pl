use strict;
use utf8;

package data::record_list;

# key は保存キーの接頭辞、label は画面に表示する呼び名。
# nameField は名称欄、titleField は複数レコード用のタイトル欄、fields はレコードの保存キーを指定する。
sub new {
  my ($class, %options) = @_;
  my $key = $options{key};
  return bless {
    %options,
    countKey => "${key}Num",
    orderKey => "${key}Order",
    formOrderKey => "${key}FormOrder",
    lastNumberKey => "${key}LastNumber",
    numberedField => qr/\A\Q$key\E([0-9]+)_(.*)\z/,
  }, $class;
}

sub key           { return $_[0]{key}; }
sub label         { return $_[0]{label}; }
sub nameField     { return $_[0]{nameField}; }
sub orderKey      { return $_[0]{orderKey}; }
sub formOrderKey  { return $_[0]{formOrderKey}; }
sub lastNumberKey { return $_[0]{lastNumberKey}; }
sub linkIdField   { return $_[0]->prefix($_[1]).$_[0]{key}.'LinkId'; }

sub count {
  my ($self, $data) = @_;
  my $count = $data->{$self->{countKey}};
  return 1 if !defined($count) || $count !~ /\A[1-9][0-9]*\z/ || $count > keys(%$data);
  return $count;
}

sub sheetTitle {
  my ($self, $data) = @_;
  return unless defined($self->{titleField}) && $self->count($data) > 1;
  my $title = $data->{$self->{titleField}} // '';
  return $title if $title =~ /\S/;
  return;
}

sub sheetName {
  my ($self, $data) = @_;
  return $self->sheetTitle($data) // $data->{$self->{nameField}};
}

sub prefix {
  my ($self, $number) = @_;
  # 先頭の保存欄に従来の単体シートと同じキーを使う。
  return $number eq '1' ? '' : $self->{key}.$number.'_';
}

sub prefixes {
  my ($self, $data) = @_;
  return map { $self->prefix($_) } 1 .. $self->count($data);
}

sub _isPositiveDecimal {
  return defined($_[0]) && $_[0] =~ /\A[1-9][0-9]*\z/;
}

sub _isFormNumber {
  my ($number) = @_;
  # フォームの欄番号は JavaScript の Number で管理する。
  return _isPositiveDecimal($number) && $number <= 9_007_199_254_740_991;
}

sub _isLinkId {
  return defined($_[0]) && $_[0] =~ /\A[A-Za-z0-9_-]+\z/;
}

sub _validLinkIds {
  my ($ids) = @_;
  return 0 unless @$ids;
  my %seen;
  return !grep { !_isLinkId($_) || $seen{$_}++ } @$ids;
}

sub order {
  my ($self, $data) = @_;
  my $count = $self->count($data);
  my $savedOrder = $data->{$self->{orderKey}};
  # 本番版の単体シートには件数も並び順も記録されていない。
  return ('1') if !defined($data->{$self->{countKey}}) && !defined($savedOrder);
  my @order = split /,/, ($savedOrder // ''), -1;
  return @order if @order == $count && _validLinkIds(\@order);
  return ();
}

sub orderError { return "409:$_[0]{label}のリンクID情報が欠落または不正です。編集画面で設定してください。"; }

sub _lastNumber {
  my ($self, $data, @numbers) = @_;
  my $last = '1';
  # 先頭にゼロのない正の整数は、桁数と文字列の順で比較できる。
  foreach my $number ($data->{$self->{lastNumberKey}}, @numbers){
    next unless _isPositiveDecimal($number);
    $last = $number if (length($number) <=> length($last) || $number cmp $last) > 0;
  }
  return $last;
}

sub _remapFields {
  my ($self, $data, $positions) = @_;
  my %fields;
  foreach my $key (keys %$data){
    my ($number, $field) = $key =~ $self->{numberedField};
    if(!defined $number){
      next unless $key =~ $self->{fields};
      ($number, $field) = (1, $key);
    }
    my $position = $positions->{$number};
    $fields{$self->prefix($position).$field} = $data->{$key}
      if defined($position) && $field =~ $self->{fields};
    delete $data->{$key};
  }
  @$data{keys %fields} = values %fields;
}

# 保存位置はフォームの欄番号に使い、リンクIDは別の入力欄に入れる。
sub prepareForm {
  my ($self, $data, $latest) = @_;
  my @ids = $self->order($data);
  my @positions = 1 .. $self->count($data);
  $latest //= {};
  if(!@ids){
    my @savedIds = split /,/, ($data->{$self->{orderKey}} // ''), -1;
    @ids = map { _isLinkId($_) ? $_ : '' } @savedIds if @savedIds == @positions;
  }
  $data->{$self->linkIdField($_)} = $ids[$_ - 1] // '' foreach @positions;
  $data->{$self->{formOrderKey}} = join ',', @positions;
  $data->{$self->{lastNumberKey}} = $self->_lastNumber($data, @ids, $latest->{$self->{lastNumberKey}});
  return @positions;
}

# フォームの欄を表示順に詰め、対応するリンクIDを記録する。
sub normalizeForm {
  my ($self, $data, %opt) = @_;
  my $formOrderKey = $self->{formOrderKey};
  if(!exists $data->{$formOrderKey}){
    if($opt{requireLinkIds}){
      my @ids = $self->order($data);
      return $self->orderError() unless @ids;
      $data->{$self->{orderKey}} = join ',', @ids;
    }
    return;
  }
  my @order = split /,/, ($data->{$formOrderKey} // ''), -1;
  return "400:$self->{label}の並び順が不正です。"
    if !_validLinkIds(\@order)
    || grep { !_isFormNumber($_) || !exists $data->{$self->prefix($_).$self->{nameField}} } @order;

  my @ids = map { $data->{$self->linkIdField($_)} } @order;
  my $validIds = _validLinkIds(\@ids);
  return "400:$self->{label}のリンクIDには半角英数字・ハイフン・アンダーバーを使用し、シート内で重複しないようにしてください。"
    if !$validIds && !$opt{allowInvalidIds};
  @ids = map { _isLinkId($_) ? $_ : '' } @ids unless $validIds;

  delete $data->{$formOrderKey};
  delete $data->{$self->linkIdField(1)};
  $self->_remapFields($data, { map { $order[$_ - 1] => $_ } 1 .. @order });
  $data->{$self->{countKey}} = scalar @order;
  $data->{$self->{orderKey}} = join ',', @ids;
  $data->{$self->{lastNumberKey}} = $self->_lastNumber($data, @ids);
  return;
}

sub select {
  my ($self, $data, $id) = @_;
  return (undef, "400:$self->{label}のリンクIDは半角英数字・ハイフン・アンダーバーで指定してください。")
    unless _isLinkId($id);
  my @ids = $self->order($data);
  return (undef, $self->orderError()) unless @ids;
  my ($position) = grep { $ids[$_ - 1] eq $id } 1 .. @ids;
  return (undef, "404:指定されたリンクIDの$self->{label}は見つかりませんでした。")
    if !defined $position;

  my %record = %$data;
  delete $record{$self->{lastNumberKey}};
  delete $record{$self->{titleField}} if defined $self->{titleField};
  $record{$self->{countKey}} = 1;
  $record{$self->{orderKey}} = $id;
  $self->_remapFields(\%record, { $position => 1 });
  return (\%record, undef);
}

1;
