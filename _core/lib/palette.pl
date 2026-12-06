################## チャットパレット ##################
use strict;
#use warnings;
use utf8;
use open ":utf8";
use feature 'say';

require $set::lib_palette_sub;

my $id   = $::in{id};
my $tool = $::in{tool} || $::in{paletteTool};
my $log  = $::in{log}; #バックアップ情報読み込み
my $editing = $::in{editingMode};

if($editing){ outputChatPaletteTemplate(); } else { outputChatPalette(); }
### チャットパレット出力 #############################################################################
sub outputChatPalette {
  my ($file, $type, $author) = findSheet($id);

  changeFileByType($type);

  our %pc = ();
  if($::in{propertiesall}){ $pc{chatPalettePropertiesAll} = 1 }

  my $datatype = $log ? 'logs' : 'data';

  foreach (readSheetRecordLines $set::char_dir, $file, $datatype, $log){
    chomp;
    my ($key, $value) = split(/<>/, $_, 2);
    $pc{$key} = $value;
  }
  if($log){
    %pc = (%pc, getLatestData($set::char_dir, $file, 'protect', 'forbidden'));
  }
  if($pc{forbidden}){
    my $LOGIN_ID = check;
    unless(
      ($pc{protect} eq 'none') || 
      ($author && ($author eq $LOGIN_ID || $set::masterid eq $LOGIN_ID))
    ){
      print "Content-type: text/plain; charset=UTF-8\n\n";
      say "エラー：閲覧権限がありません。\n";
      exit;
    }
  }
  if (defined &setupPaletteData) { setupPaletteData(); }

  my $literalAmpersand;
  do {
    $literalAmpersand = "\x{E000}".randomId(12)."\x{E000}";
  } while grep { defined($_) && index($_, $literalAmpersand) >= 0 } values %pc;
  $pc{ver} =~ s/^([0-9]+)\.([0-9]+)\.([0-9]+)$/$1.$2$3/;
  if($pc{ver} < 1.11001){ $pc{paletteUseBuff} = 1; }

  my ($preset, $defaultProperties, $aliases) = prepareChatPalette(\%pc, $type, literalAmpersand => $literalAmpersand);
  $pc{chatPalette} =~ s/<br>/\n/gi;
  if(!$tool){ $preset = swapWordAndCommand($preset); }

  my $insertType = $pc{paletteInsertType} // '';
  my $otherPalette = $insertType eq 'begin' || $insertType eq 'end' ? $preset : undef;
  $pc{chatPalette} = normalizePaletteVariableReferences($pc{chatPalette}, $aliases, $otherPalette);
  if ($insertType eq 'begin'){ $pc{chatPalette} = $pc{chatPalette}."\n".$preset; }
  elsif($insertType eq 'end'){ $pc{chatPalette} = $preset."\n".$pc{chatPalette}; }
  else {
    $pc{chatPalette} = $preset if !$pc{chatPalette};
  }
  if($tool){ $pc{chatPalette} =~ s/<br>/\\n/gi; }
  else { $pc{chatPalette} =~ s/\\n/<br>/gi; }

  my $properties;
  $properties .= $_."\n" foreach( $pc{chatPalettePropertiesAll} ? @$defaultProperties : filterByUsedOnly($pc{chatPalette}, $defaultProperties) );

  $properties =~ s/\n+$//g;

  foreach ($pc{chatPalette}, $properties){
    s/&lt;/</gi;
    s/&gt;/>/gi;
    s/\Q$literalAmpersand\E/&/g;
  }

  ### 出力 --------------------------------------------------
  print "Content-type: text/plain; charset=UTF-8\n\n";
  say $pc{chatPalette}, "\n";
  say $properties;
}

### サブルーチン #####################################################################################
sub swapWordAndCommand {
  my @palette = split(/\n/, shift);
  foreach (@palette){
    if($_ =~ /^[0-9a-z:+\-\{\(]/i){
      my ($command, $word) = split(/ /, $_, 2);
      if($command && $word){
        $_ = "$word $command";
      }
    }
  }
  return join("\n", @palette);
}

# 抽選コマンドをつくる
sub makeChoiceCommand {
  my $count = shift;
  my @sourceItems = @{shift;};
  my %bot = %{shift;};

  sub validateItems {
    my @sources = @{shift;};
    my %_bot = %{shift;};

    my @validated = ();

    foreach my $item (@sources) {
      next if $item =~ /^[\s　]*$/;

      if ($_bot{YTC}) {
        $item =~ s/,/_/g;
      }
      elsif ($_bot{BCD}) {
        $item =~ s/ /_/g;
      }
      else {
        next;
      }

      push(@validated, $item);
    }

    return @validated;
  }

  my @validatedItems = validateItems(\@sourceItems, \%bot);
  return '' unless @validatedItems;

  if ($bot{YTC}) {
    return "${count}\$" . join(',', @validatedItems) . "\n";
  }

  if ($bot{BCD}) {
    return ($count > 1 ? "x${count} " : '') . 'choice ' . join(' ', @validatedItems) . "\n";
  }

  return '';
}

sub outputChatPaletteTemplate {
  use JSON::PP;
  my $type = $::in{type};
  changeFileByType($type);
  require $set::lib_calc_char;
  our %pc;
  for (param()){ $pc{$_} = decode('utf8', param($_)) }
  %pc = dataCalc(\%pc);
  if (defined &setupPaletteData) { setupPaletteData(); }
  my ($preset, $properties) = prepareChatPalette(\%pc, $type, preview => 1);
  my %json = (preset => $preset);
  $json{preset} =~ s/<br>/\\n/gi if $pc{paletteTool};
  if(!$pc{paletteTool}){ $json{preset} = swapWordAndCommand($json{preset}); }
  $json{properties} .= "$_\n" foreach @$properties;

  $json{unitStatus} = createUnitStatus(\%pc);
  print "Content-type: application/json; charset=UTF-8\n\n";
  print JSON::PP->new->canonical(1)->encode( \%json );
}

sub prepareChatPalette {
  my ($pc, $type, %opt) = @_;
  my $urlMarker;
  do {
    $urlMarker = "\x{E001}".randomId(12)."\x{E001}";
  } while grep { defined($_) && index($_, $urlMarker) >= 0 } values %$pc;

  my %urlIndex;
  my $removeTags = $pc->{paletteRemoveTags};
  my %variableNameFields = (
    sw2 => qr/\A(?:magicPowerNameFC[0-9]+|skills)\z/,
    dx3 => qr/\A(?:skill(?:Ride|Art|Know|Info)[0-9]+Name|weapon[0-9]+Skill)\z/,
    gc  => qr/\A(?:skill[A-Za-z]+[0-9]+LabelBranch|weaponTotalSkill|(?:action|reaction)Set[0-9]+Skill)\z/,
  );
  my $variableNameFields = $variableNameFields{$set::game};
  foreach my $key (keys %$pc){
    my $className = $set::game eq 'sw2' && $key =~ /\A(?:commonClass[0-9]+|freeClass[0-9]+Name)\z/;
    $pc->{$key} = formatPaletteText($pc->{$key}, $removeTags, %opt,
      urlMarker => $urlMarker, urlIndex => \%urlIndex, className => $className,
      monsterSkills => $set::game eq 'sw2' && $type eq 'm' && $key eq 'skills',
      omitRuby => $className || ($variableNameFields && $key =~ $variableNameFields));
  }

  my ($preset, $properties, $aliases) = buildPalette($pc, $type);
  if(%urlIndex){
    # プリセットと既定変数の組み立てに同じ保護済みの値を使う。
    my @urls;
    while(my ($url, $index) = each %urlIndex){
      if(defined(my $literalAmpersand = $opt{literalAmpersand})){
        $url =~ s/&amp;(?=(?:lt|gt);)/$literalAmpersand/gi;
        $url =~ s/&amp;/&/g;
      }
      $urls[$index] = $url;
    }
    s/\Q$urlMarker\E([0-9]+);/$urls[$1]/g foreach ($preset, @$properties, values %$pc);
    my %restoredAliases;
    foreach my $name (keys %$aliases){
      my ($oldName, $newName) = ($name, $aliases->{$name});
      s/\Q$urlMarker\E([0-9]+);/$urls[$1]/g foreach ($oldName, $newName);
      $restoredAliases{$oldName} = $newName;
    }
    $aliases = \%restoredAliases;
  }
  return ($preset, $properties, $aliases);
}

sub buildPalette {
  my ($pc, $type) = @_;
  my $manualPalette;
  if(($pc->{paletteInsertType} // '') =~ /\A(?:begin|end)\z/){
    $manualPalette = ($pc->{chatPalette} // '') =~ s/<br>/\n/gir;
  }
  my $buffs = $set::game eq 'sw2' && !$pc->{paletteUseBuff} ? {} : undef;
  my $preset = palettePreset($tool, $type, $buffs);
  my $aliases = defined &paletteVariableAliases ? paletteVariableAliases($type) : {};
  $preset = normalizePaletteVariableReferences($preset, $aliases, $manualPalette);
  my @properties = paletteProperties($tool, $type, linksFormatted => 1);
  $preset = palettePresetSimple($preset, \@properties) if !$pc->{paletteUseVar} && defined &palettePresetSimple;
  $preset = deletePalettePresetBuff($preset, $buffs, $manualPalette) if !$pc->{paletteUseBuff};
  return ($preset, \@properties, $aliases);
}

sub normalizePaletteVariableReferences {
  my ($text, $aliases, $otherPalette) = @_;
  return $text if !defined($text) || !%$aliases;

  # 結合するパレットに手書きの変数定義があれば、その参照を優先する。
  my %aliases = %$aliases;
  foreach my $source ($text, $otherPalette // ''){
    delete $aliases{$_} foreach $source =~ m{^//([^=\r\n]+)=}gm;
  }
  $text =~ s{(?<!\{)\{([^{}\r\n]+)\}(?!\})}{'{'.($aliases{$1} // $1).'}'}ge if %aliases;
  return $text;
}

sub deletePalettePresetBuff {
  my ($text, $buffs, $manualPalette) = @_;
  my $keepDefinitions = defined $buffs;
  if($keepDefinitions){
    # 手書きの定義があれば、同名の自動定義を展開しない。
    foreach my $source ($text, $manualPalette // ''){
      delete $buffs->{$_} foreach $source =~ m{^//([^=\r\n]+)=}gm;
    }
  }
  else {
    $buffs = { $text =~ m{^//(.+?)=(.*)$}gm };
  }
  my $hit;
  foreach(0 .. 100){
    $hit = 0;
    foreach my $name (keys %$buffs){
      if($text =~ s/\{\Q$name\E\}/$buffs->{$name}/g){ $hit = 1; }
    }
    last if !$hit
  }
  $text =~ s#^//.+?=.*?(\n|$)##gm unless $keepDefinitions;
  $text =~ s{^(?!//)[^\n]+}{
    my $line = $&;
    $line =~ s/\$\+0//g;
    $line =~ s/\#0//g;
    $line =~ s/\+0//g;
    $line =~ s/\+\(\)//g;
    $line;
  }gme;
  $text =~ s/^### ■バフ・デバフ\n//g;
  
  return $text;
}

sub filterByUsedOnly {
  my ($palette, $properties) = @_;
  my @usedProperties;
  my $hit = 1;
  foreach (0 .. 100){
    $hit = 0;
    foreach my $line (@$properties){
      if($line =~ "^//(.+?)="){
        my $var = $1;
        if   ($palette =~ "^//\Q$var\E="){ ; }
        elsif($palette =~ /\{\Q$var\E\}/){ $palette .= $line."\n"; $hit = 1 }
      }
    }
    last if !$hit;
  }
  foreach (@$properties){
    if($_ =~ "^//(.+?)="){
      my $var = $1;
      if($palette =~ /\{\Q$var\E\}/){ push @usedProperties, $_; }
    }
    else {
      push @usedProperties, $_;
    }
  }
  return @usedProperties;
}

sub formatPaletteText {
  my ($text, $removeTags, %opt) = @_;
  $text //= '';
  if($opt{preview}){
    # 編集中のリンクでも、未エスケープの > を区切りとして扱う。
    $text =~ s/(\[\[(?:(?!<br>|\]\]).)+?)(?:&gt;|>)((?:(?!<br>)[^"])+?\]\])/$1&gt;$2/gi;
  }

  # 裸の URL を退避し、URL 内の角括弧や文字参照を装飾として処理しない。
  if($text =~ m{https?://}i){
    my $urlIndex = $opt{urlIndex};
    my $link = paletteLinkPattern();
    my $urlChar = $opt{preview} ? qr{[^\s<>"\[\]]} : qr{(?!&(?:lt|gt|quot);)[^\s<>"\[\]]}i;
    $text =~ s{
      (?(DEFINE)(?<explicitPaletteLink>$link))
      (?:
        (?&explicitPaletteLink)
        | (?<url>https?://(?:$urlChar|(?!(?&explicitPaletteLink))\[$urlChar*\])+)
      )
    }{
      if(defined(my $url = $+{url})){
        # 技能名末尾の括弧書きは、後から取り除けるよう URL の外に残す。
        my $suffix = '';
        if($opt{className} && $+[0] == length($text) && $url =~ s/([(（].+?[）)])\z//){
          $suffix = $1;
        }
        elsif($opt{monsterSkills}){
          ($url, $suffix) = splitPaletteMonsterSkillURL($url, substr($text, 0, $-[0]));
        }
        $urlIndex->{$url} //= scalar keys %$urlIndex;
        $opt{urlMarker}.$urlIndex->{$url}.';'.$suffix;
      }
      else { $& }
    }egix;
  }

  if($removeTags){
    my $lineBreak = $opt{preview} ? '<br>' : '&lt;br&gt;';
    $text = unescapeTags($text =~ s/\Q$lineBreak\E/{BREAKTAG}/gr);
    $text = removeRuby($text) if $opt{omitRuby};
    my @parts = split /<a href="([^"]*)"(?: target="_blank")?>(.*?)<\/a>/s, $text, -1;
    my $plainText = removeTags(shift(@parts) // '');
    while(@parts){
      my ($url, $label, $followingText) = splice @parts, 0, 3;
      # 自動リンクではリンク先のURLが表示名になるため、そのまま出力する。
      if($label ne $url || $url !~ m{\Ahttps?://}i){
        $label = unescapePaletteLinkEntities(removeTags($label), $opt{literalAmpersand});
      }
      $plainText .= $label . removeTags($followingText);
    }
    $text = $plainText =~ s/{BREAKTAG}/<br>/gr;
  }
  else {
    $text = stripPaletteLinks($text, $opt{literalAmpersand});
  }

  # リンク名と後続の本文を連結してから、再変換される & だけを保護する。
  if(defined(my $literalAmpersand = $opt{literalAmpersand})){
    $text =~ s/\Q$literalAmpersand\E(?!(?i:lt|gt);)/&/g;
  }
  return $text;
}

sub paletteLinkPattern {
  my $sheetLink = sheetLinkPattern();
  return qr{
    \[\[(?<linkLabel>.+?)&gt;(?:(?!<br>)[^"])+?\]\]
    | $sheetLink
  }ix;
}

sub stripPaletteLinks {
  my ($text, $literalAmpersand) = @_;
  $text =~ s/&amp;/&/g;
  $text =~ s/&quot;/"/g;
  $text =~ s/&lt;br&gt;/\n/gi;

  if($set::game eq 'sw2'){
    $text =~ s/\[(魔|刃|打|流|ア|テ|特|常|準|宣|主|常)\]/&#91;$1&#93;/;
  }

  my $link = paletteLinkPattern();
  # 復元した表示名を再びリンクとして処理しないよう、一度の置換で変換する。
  $text =~ s{
    $link
    | &\#91;(?<icon>.)&\#93;
  }{
    defined($+{icon}) ? "[$+{icon}]" : unescapePaletteLinkEntities($+{linkLabel} // $+{label}, $literalAmpersand)
  }egix;
  
  $text =~ s/\n/<br>/gi;
  return $text;
}

sub unescapePaletteLinkEntities {
  my ($text, $literalAmpersand) = @_;
  $text =~ s/&#38;/$literalAmpersand/g if defined $literalAmpersand;
  return $text =~ s/&#(38|62|91|93);/chr($1)/ger;
}

1;
