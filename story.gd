extends RefCounted

const Runtime = preload("res://story_runtime.gd")

const DISTRICTS := [
	"司法与行政区", "试验与训练区", "国际展览区", "食品设施区", "大学生活区", "娱乐区",
	"中学校园与商业街", "教职员住宅与老街区", "工艺美术区", "特殊管理与能源区", "外环仓库街", "神学学校区",
	"小学与幼儿园区", "留学生区", "繁华街与电视台", "学生打工与商业街区", "工业制造区",
	"能力开发名校区", "再开发荒废区", "运动工程校区", "山岳水源与水坝区", "立体地下都市区", "航空航天与国际机场"
]

static func create_runtime(root_dir: String = Runtime.DEFAULT_DATA_ROOT) -> Runtime:
	return Runtime.new(root_dir)
