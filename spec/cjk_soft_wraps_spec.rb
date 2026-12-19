# frozen_string_literal: true

require_relative 'spec_helper'

describe 'EPUB CJK soft wraps' do
  let(:fiction) { fixture_file('cjk-soft-wraps/book.adoc') }
  let(:book_attribute) { 'ebook-cjk-soft-wraps' }

  def chapter_for(book)
    content = book.item_by_href('_chapter.xhtml').content
    Nokogiri::XML(content) { |config| config.strict.nonet }
  end

  def find_id(doc, name)
    doc.at_css "##{name}"
  end

  it 'keeps the original line endings by default' do
    book, = to_epub fiction
    expect(find_id(chapter_for(book), 'cjk').text).to eq("海邊的風\n刮過窗戶。")
  end

  it 'folds Han and punctuation boundaries without changing spaces or mixed scripts' do
    book, = to_epub fiction, attributes: { book_attribute => '' }
    doc = chapter_for book
    expect(doc.root['lang']).to eq('zh-Hant')
    expect(doc.root['xml:lang']).to eq('zh-Hant')
    expect(find_id(doc, 'cjk').text).to eq('海邊的風刮過窗戶。')
    expect(find_id(doc, 'punctuation').text).to eq('風來了，雨也來了。')
    expect(find_id(doc, 'ascii').text).to eq("A breeze opens\nthe window.")
    expect(find_id(doc, 'mixed').text).to eq("海邊 Open\nSource 讀者。")
    expect(find_id(doc, 'mixed-cjk-ascii').text).to eq("正在讀\nEPUB 的文字。")
    expect(find_id(doc, 'space').text).to eq('海邊的風 刮過窗戶。')
    expect(find_id(doc, 'fullwidth-space').text).to include('風　')
  end

  it 'joins Japanese kanji, kana, the prolonged sound mark, and brackets only at soft wraps' do
    book = to_epub <<~ADOC
      = Japanese
      :doctype: book
      :lang: ja-JP
      :ebook-cjk-soft-wraps:

      == Chapter

      [#kana]
      「レジデンシー
      東京」で応
      募
      しました
      。」
    ADOC
    expect(find_id(chapter_for(book), 'kana').text).to eq('「レジデンシー東京」で応募しました。」')
  end

  it 'folds after marked CJK characters without changing their Unicode form or folding marked Latin text' do
    book = to_epub <<~ADOC
      = Marked prose
      :doctype: book
      :lang: ja-JP
      :ebook-cjk-soft-wraps:

      == Chapter

      [#nfc]
      しらかば
      たき

      [#nfd]
      しらかは\u3099
      たき

      [#ivs]
      葛\u{e0100}
      飾区

      [#halfwidth]
      ﾊﾞ
      ﾀ

      [#latin]
      Cafe\u0301
      漢字

      [#latin-with-han-mark]
      A\u{16ff0}
      漢字

      [#cjk-to-latin]
      は\u3099
      Open

      [#code-marks]
      `は\u3099
      たき`
    ADOC
    doc = chapter_for book
    expect(find_id(doc, 'nfc').text).to eq('しらかばたき')
    expect(find_id(doc, 'nfd').text).to eq("しらかは\u3099たき")
    expect(find_id(doc, 'ivs').text).to eq("葛\u{e0100}飾区")
    expect(find_id(doc, 'halfwidth').text).to eq('ﾊﾞﾀ')
    expect(find_id(doc, 'latin').text).to eq("Cafe\u0301\n漢字")
    expect(find_id(doc, 'latin-with-han-mark').text).to eq("A\u{16ff0}\n漢字")
    expect(find_id(doc, 'cjk-to-latin').text).to eq("は\u3099\nOpen")
    expect(find_id(doc, 'code-marks').at_css('code').text).to eq("は\u3099\nたき")
  end

  it 'does not fold Korean word boundaries, including Hanja, or opt in for other languages' do
    %w[ko en].each do |lang|
      book = to_epub <<~ADOC
        = Control
        :doctype: book
        :lang: #{lang}
        :ebook-cjk-soft-wraps:

        == Chapter

        [#control]
        漢字
        讀書
      ADOC
      expect(find_id(chapter_for(book), 'control').text).to eq("漢字\n讀書")
    end
  end

  it 'retains hard breaks, tags and attributes, code and verse' do
    original, = to_epub fiction
    baseline = chapter_for original
    book, = to_epub fiction, attributes: { book_attribute => '' }
    doc = chapter_for book
    %w[explicit block-hardbreak signature cross-tag inline-code raw-attribute raw-preserve raw-korean raw-white-space].each do |id|
      expect(find_id(doc, id).to_xml).to eq(find_id(baseline, id).to_xml), id
    end
    expect(find_id(doc, 'emphasis').at_css('strong').text).to eq('海邊的風刮過窗戶。')
    expect(doc.css('pre').map(&:to_xml)).to eq(baseline.css('pre').map(&:to_xml))
  end

  it 'processes the opt-in through the actual CLI and emitted EPUB archive' do
    out_file = temp_file 'cjk.epub'
    _, _, res = run_command asciidoctor_epub3_bin, '-a', book_attribute, '-o', out_file.to_s, fiction.to_s
    expect(res.exitstatus).to eq(0)
    Zip::File.open out_file do |zip|
      chapter = Nokogiri::XML zip.read('EPUB/_chapter.xhtml')
      expect(find_id(chapter, 'cjk').text).to eq('海邊的風刮過窗戶。')
      expect(find_id(chapter, 'explicit').css('br').size).to eq(1)
      expect(find_id(chapter, 'mixed').text).to eq("海邊 Open\nSource 讀者。")
    end
  end
end
