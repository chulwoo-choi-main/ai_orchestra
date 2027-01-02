import AppKit

/// 화면 없이 만드는 테스트용 실행 방법.
/// SellerStudio --cli settings
/// SellerStudio --cli setup [--item fonts] [--item voice ..]   필요한 것을 설치한다. `--item`이 없으면 빠진 것을 모두 설치한다. `--list`면 보기만 한다
/// SellerStudio --cli usage   AI마다 남은 사용 한도를 보여 준다
/// SellerStudio --cli shorts|detail --photo a.jpg [--photo b.jpg] [--name ..] [--features ..] [--shipping ..]
///   [--width 860|780] [--out 폴더] [--basic] [--full] [--clean 이물질 지우기] [--staged 연출.jpg] [--no-voice] [--no-music] [--motion 장면을 동영상으로] [--live 사람이 상품을 쓰는 동영상으로] [--fast 숏폼을 빠르게] [--capcut 캡컷 편집용 파일도 저장] [--voice F1] [--speed 1.0]
///   [--reference 참고영상.mp4] [--copy 문구.json [--check 저장한 문구도 사실 확인] [--shuffle 상세페이지 모양만 다시 뽑기]] [--recent "전에 만든 디자인"]
/// SellerStudio --cli clean --photo a.jpg --out 폴더   사진에서 워터마크와 이물질만 지워 본다
/// SellerStudio --cli cut --folder 상세페이지폴더 --band 1200-1800 [--band ..] | --restore   상세페이지에서 이 높이(픽셀)를 차례로 제거하거나 처음으로 되돌린다
///   [--texts 고칠 수 있는 글자 보기] [--edit '{"1000":{"text":"새 글","size":80,"color":"#cc0000","font":"AppleMyungjo","weight":700,"italic":true}}']   번호 끝 세 자리가 900부터면 새 글자: {"1900":{"text":"새 글자","spot":{"x":60,"y":80,"size":40,"color":"#171a21","accent":"#cc0000"}}}
/// SellerStudio --cli find --name 상품명 [--out 폴더]   판매 중인 상품과 이미지를 찾는다. `--url 주소`면 그 페이지만 읽는다
/// SellerStudio --cli study --photo a.jpg [--name 상품명]   이 상품의 공식 페이지와 사실을 조사한다
/// SellerStudio --cli shoot --photo a.jpg --name .. --filter 카페 [--filter 어두운] [--count 4] --out 폴더   제품 이미지를 만든다
/// SellerStudio --cli voices --out 폴더   목소리마다 미리 듣기 소리를 만든다
/// SellerStudio --cli cuts --reference 참고영상.mp4 [--out 폴더]   참고영상에서 장면이 바뀌는 때를 찾는다
/// SellerStudio --cli look --photo a.jpg   사진 속 상품을 AI가 어떻게 읽는지 본다
/// SellerStudio --cli draw --photo a.jpg --look 상품.json --scene "영어 장면" --out 폴더   AI에 묻지 않고 이미지만 그린다
enum CommandLineTool {
    static func start() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        Task { @MainActor in
            let log = WorkLog()
            var status: Int32 = 0
            do { try await WorkLog.$current.withValue(log) { try await run(Array(CommandLine.arguments.dropFirst(2))) } } catch {
                FileHandle.standardError.write(Data("실패: \(error.localizedDescription)\n".utf8))
                status = 1
            }
            for step in log.steps {
                let end = step.end.map { "\(clockTime($0)) \(step.state == .done ? "완료" : "멈춤"), \(clock(max(1, $0.timeIntervalSince(step.start))))" }
                print("[단계] \(step.name): \(end ?? "마치지 못함")")
            }
            exit(status)
        }
        app.run()
    }

    @MainActor
    private static func run(_ list: [String]) async throws {
        setvbuf(stdout, nil, _IOLBF, 0) // 파일로 이어 써도 진행 상황이 바로 보이게 한다.
        let args = Arguments(list: list)
        switch list.first {
        case "settings": Settings.check()
        case "setup": try await setup(args)
        case "usage": await usage()
        case "voices": try await voices(args)
        case "cuts": try await cuts(args)
        case "look": print(await CopyWriter.look(photos: try args.photos(), info: args.info)?.text ?? "읽지 못했어요.")
        case "clean": try await clean(args)
        case "draw": try await draw(args)
        case "cut": try await cut(args)
        case "find": try await find(args)
        case "study": try await study(args)
        case "shoot": try await shoot(args)
        case "shorts": try await shorts(args)
        case "detail": try await detail(args)
        default: throw AppError("할 일을 적어 주세요: settings, setup, usage, shorts, detail, shoot, clean, cut, find, study, voices, cuts, look, draw")
        }
    }
}
