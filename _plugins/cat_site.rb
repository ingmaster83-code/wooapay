# frozen_string_literal: true
# 우아페이: 업종 × 지역 목록 페이지
require_relative 'cat_pages'

module WooaCatSite
  # 업종 => [slug, 업종 문자열 판별식, 상호 판별식]. 위에서부터 처음 맞는 하나로 분류한다.
  GROUPS = {
    '편의점' => ['convenience', /편의점/, /GS25|지에스25|\bCU|씨유|세븐일레븐|이마트24|미니스톱/i],
    '카페·베이커리' => ['cafe', /커피|음료점|카페|제과|제빵|휴게음식|다과/, /카페|커피|베이커리|제과점|빵집|cafe|coffee|뚜레쥬르|파리바게/i],
    '약국' => ['pharmacy', /약국|의약품/, /약국/],
    '병원·의원' => ['clinic', /의원|병원|치과|한의|보건업|\A보건/, /의원|치과|한의원|병원/],
    '운동·레저' => ['sports', /헬스|스포츠|레저|레크|도장|노래|당구|볼링|골프|PC방|오락/i, /헬스|휘트니스|피트니스|태권도|노래|당구|볼링|골프|필라테스|요가/],
    '학원·교육' => ['academy', /학원|교습|교육/, /학원|교습소|공부방/],
    '미용·뷰티' => ['beauty', /미용|이용업|이용 및|이발|피부|네일|화장품|목욕/, /미용실|헤어|hair|네일|뷰티|이발|에스테틱/i],
    '마트·식료품' => ['mart', /슈퍼|마트|식료품|정육|축산|청과|농산|수산|농 ?수 ?축|종합 소매|방앗간|떡/, /마트|슈퍼|정육|청과|수산|방앗간|떡집|반찬|식자재/],
    '음식점' => ['food', /음식|한식|중식|일식|양식|치킨|분식|주점|뷔페|외식/, /식당|치킨|분식|국밥|갈비|고기|횟집|중화|반점|피자|족발|국수|곱창|삼겹|김밥|포차/],
    '의류·잡화' => ['fashion', /의류|의복|신발|잡화|가방|안경|시계|귀금속|섬유|직물/, /의류|패션|안경|금은|신발|슈즈/],
    '자동차·주유' => ['car', /자동차|주유|정비|타이어|충전소/, /카센타|카센터|타이어|주유소|모터스|공업사/],
    '세탁·수선' => ['laundry', /세탁|수선/, /세탁|크리닝|클리닝|수선/],
    '숙박' => ['stay', /숙박/, /모텔|호텔|펜션|여관|민박/],
    '꽃·반려동물' => ['flower-pet', /화원|화초|애완|반려|동물/, /꽃|화원|플라워|애견|동물/],
    '생활·가전·가구' => ['living', /가전|가구|건축|철물|주방|가정|인테리어|문구|서적|컴퓨터|통신/, /가구|가전|철물|문구|서점|인테리어|휴대폰/]
  }.freeze

  def self.clean_sector(value)
    s = value.to_s.strip
    half = s.length / 2
    s.length.even? && half.positive? && s[0, half] == s[half..] ? s[0, half] : s
  end

  def self.group_of(sector, name)
    unless sector.empty?
      hit = GROUPS.find { |_, (_, rx, _)| sector =~ rx }
      return hit.first if hit
    end
    GROUPS.find { |_, (_, _, rx)| name =~ rx }&.first
  end

  class Generator < Jekyll::Generator
    safe true
    priority :low

    def generate(site)
      files = Dir.glob(File.join(site.source, '_rawdata/pay_*.json')).reject { |f| File.basename(f) == 'pay_raw.json' }
      items = files.flat_map do |f|
        JSON.parse(File.read(f, encoding: 'utf-8')).filter_map do |r|
          sector = WooaCatSite.clean_sector(r['sector'])
          group = WooaCatSite.group_of(sector, r['storeName'].to_s)
          next unless group

          dong = r['dong'].to_s
          dong = WooaCat.recover_dong(r['addr']) || dong if dong == '기타'
          extra = [r['localBill'], r['mainProduct']].reject { |v| v.to_s.empty? }.join(' · ')
          { name: r['storeName'], cats: [group], sido: r['doShort'], city: r['sigungu'].to_s.strip, dong: dong,
            addr: r['addr'], phone: r['tel'].to_s, sub: sector, extra: extra, bill: r['localBill'].to_s, ref: r['refDate'].to_s }
        end
      end

      builder = WooaCat::Builder.new(site, items, conf)
      n = builder.build
      site.pages.each do |page|
        sido = page.data['doShort']
        next unless sido && %w[do sigungu dong].include?(page.data['layout'])

        city = page.data['layout'] == 'do' ? nil : page.data['sigungu']
        dong = page.data['layout'] == 'dong' ? page.data['dong'] : nil
        page.data['catLinks'] = builder.links_for(sido, city, dong)
      end
      Jekyll.logger.info 'CatGenerator:', "업종×지역 페이지 #{n}개"
    end

    private

    def conf
      {
        slugs: GROUPS.to_h { |c, v| [c, v[0]] },
        labels: GROUPS.keys.to_h { |c| [c, "지역화폐 #{c} 가맹점"] },
        title_tail: '지역사랑상품권 사용처',
        index_title: '업종별 지역화폐 가맹점 찾기',
        index_lead: '업종을 고르면 지역화폐(지역사랑상품권)를 쓸 수 있는 가게를 시도, 시군구, 동네별로 볼 수 있습니다.',
        source: '전국지역화폐가맹점표준데이터 기준입니다. 업종은 등록된 업종명과 상호의 단어로 나눈 것이며, 데이터가 등록되지 않은 지자체는 빠져 있습니다. 가맹 여부는 결제 전에 확인하세요.',
        stats: method(:stats),
        faq: [
          ['어떤 상품권을 쓸 수 있나요?', '지역마다 발행하는 상품권이 다릅니다. 각 가게에 표시된 상품권 이름을 확인하세요.'],
          ['목록에 있으면 지금도 결제되나요?', '데이터 기준일 이후 가맹이 해지됐을 수 있습니다. 결제 전에 가게에 확인하세요.']
        ]
      }
    end

    def stats(list, _cat)
      lines = []
      bills = WooaHub.tally(list.map { |i| i[:bill] })
      lines << "사용 상품권: #{bills.first(4).map { |b, n| "#{b} #{WooaHub.comma(n)}곳" }.join(', ')}" unless bills.empty?
      with_phone = list.count { |i| !i[:phone].empty? }
      lines << "전화번호가 등록된 곳: #{WooaHub.comma(with_phone)}곳" if with_phone.positive?
      latest = list.map { |i| i[:ref] }.reject(&:empty?).max
      lines << "데이터 기준일(가장 최근): #{latest}" if latest
      return '' if lines.empty?

      %(<ul class="hub-facts">#{lines.map { |l| "<li>#{WooaHub.h(l)}</li>" }.join}</ul>)
    end
  end
end
