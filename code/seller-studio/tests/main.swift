import Foundation

// 전에 생긴 오류가 다시 생기지 않는지 확인한다. ./test.sh로 실행한다. AI와 이미지 모델은 쓰지 않는다.
// 새로 확인할 것은 맞는 파일에 더한다. 파일을 새로 만들면 여기에도 한 줄을 적는다.
bigTextTests()
cutTests()
captionPlaceTests()
marketTests()
captionRowTests()
dosageTests()
healthFoodTests()
filterTests()
featureTests()

print(failures == 0 ? "모두 통과" : "\(failures)개 실패")
exit(failures == 0 ? 0 : 1)
