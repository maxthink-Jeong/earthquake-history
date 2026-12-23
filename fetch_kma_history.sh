#!/usr/bin/env bash
# 🌟 기상청 기상자료개방포털(data.kma.go.kr) "지진정보" 조회 화면에서 국내 지진 목록(규모 2.0 이상)을
# 받아 assets/csv/eq_history.csv로 저장합니다. 로그인·인증키 없이 조회되는 공개 자료입니다.
# data.go.kr API는 최근 3일만 주기 때문에, 그 이전 기록은 이 파일을 앱에 넣어 보여줍니다.
# 앱을 업데이트할 때마다 한 번 실행해서 파일을 새로 만드세요. (포털 조회 한도: 한 번에 최대 10년)
#
# 사용법 (프로젝트 폴더에서): bash tool/history/fetch_kma_history.sh [시작 yyyyMMdd] [끝 yyyyMMdd]
# 다른 곳에 저장: OUT=파일경로 bash tool/history/fetch_kma_history.sh
set -euo pipefail
export TZ=Asia/Seoul  # 해외 서버에서 돌려도 한국 날짜 기준
START=${1:-$(date -d '-10 years +1 day' +%Y%m%d)}
END=${2:-$(date +%Y%m%d)}
URL="https://data.kma.go.kr/data/weatherReport/eqkList.do?pgmNo=654"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

curl -sL -m 90 -A "Mozilla/5.0" -c "$TMP/c" -b "$TMP/c" "$URL" -o /dev/null
curl -sL -m 180 -A "Mozilla/5.0" -c "$TMP/c" -b "$TMP/c" -X POST "$URL" \
  -d "lrgClssCd=WRN&mddlClssCd=WRN02&dataFormCd=F00503&pgmNo=654&menuNo=630" \
  -d "pageIndex=1&schListCnt=5000&startDt=$START&endDt=$END&startMag=&endMag=" \
  -o "$TMP/r.html"

TOTAL=$(grep -oE 'name="totCnt" value=[0-9]+' "$TMP/r.html" | grep -oE '[0-9]+$' || echo 0)
OUT=${OUT:-assets/csv/eq_history.csv}
{
  perl -0ne '
    while (/<tr>\s*<td>(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)<\/td>\s*<td>([\d.]+)<\/td>\s*<td>([\d.-]*)<\/td>\s*<td>([\d.-]+)<\/td>\s*<td>([\d.-]+)<\/td>\s*<td[^>]*>([^<]*)<\/td>/g) {
      my ($t,$m,$d,$la,$lo,$loc) = ($1,$2,$3,$4,$5,$6);
      $loc =~ s/^\s+|\s+$//g; $loc =~ s/,/ /g;
      print "$t,$m,$d,$la,$lo,$loc\n";
    }' "$TMP/r.html"
} > "$TMP/rows"
ROWS=$(wc -l < "$TMP/rows" | tr -d ' ')
# 확인을 통과했을 때만 저장합니다 (포털 오류로 멀쩡한 기록을 덮지 않게).
if [ "$ROWS" = 0 ] || [ "$ROWS" != "$TOTAL" ]; then
  echo "⚠️ 저장하지 않음: 포털 총 ${TOTAL}건, 읽은 것 ${ROWS}건. 포털 화면 구조가 바뀌었는지 확인하세요." >&2
  exit 1
fi
# 첫 줄: 기록 기간과 건수 (앱이 "어디까지 기록이 있는지", "잘린 파일인지" 판단할 때 사용)
{
  echo "# range,$START,$END,$ROWS"
  echo "time,mag,depth,lat,lng,loc"
  cat "$TMP/rows"
} > "$OUT"
echo "기간 $START ~ $END : ${ROWS}건 저장 → $OUT"
