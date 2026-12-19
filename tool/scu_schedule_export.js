/**
 * 四川大学教务系统课表无痛导出脚本（Feiyang_pet 离线 JSON 兜底）
 *
 * 使用方法：
 * 1. 在浏览器登录川大教务系统，进入「本学期课表」页面；
 * 2. 按 F12 打开开发者工具 -> Console（控制台），粘贴以下代码并回车；
 * 3. 脚本会自动请求当前页课表接口或抓取页面数据，并复制 JSON 到剪贴板（同时触发下载）。
 */
(async function exportScuScheduleForFeiyangPet() {
  try {
    const resp = await fetch('/student/courseSelect/thisSemesterCurriculum/callback', {
      credentials: 'include',
    });
    if (!resp.ok) {
      throw new Error('接口请求失败，状态码: ' + resp.status);
    }
    const data = await resp.json();
    const jsonStr = JSON.stringify(data, null, 2);

    if (navigator.clipboard && navigator.clipboard.writeText) {
      await navigator.clipboard.writeText(jsonStr);
      console.log('[Feiyang_pet] 课表 JSON 已复制到剪贴板，请回到飞扬娘课表页粘贴导入。');
    }

    const blob = new Blob([jsonStr], { type: 'application/json;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = 'scu_schedule_feiyang_pet.json';
    document.body.appendChild(a);
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
  } catch (err) {
    console.error('[Feiyang_pet] 导出失败，请确认当前已登录教务系统且处于本学期课表页面：', err);
    alert('导出失败：' + err.message);
  }
})();
