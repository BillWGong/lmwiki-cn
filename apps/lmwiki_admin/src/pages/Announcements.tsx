import { useEffect, useState } from 'react';
import {
  App,
  Button,
  Form,
  Input,
  Modal,
  Popconfirm,
  Select,
  Space,
  Switch,
  Table,
} from 'antd';
import {
  api,
  type Announcement,
  type AnnouncementFrequency,
  type AnnouncementKind,
} from '../api';

type FormValues = Omit<Announcement, 'id'>;

const KIND_LABELS: Record<AnnouncementKind, string> = {
  notice: '普通通知',
  maintenance: '维护通知',
  urgent: '紧急消息',
  update: '更新提示',
};

const FREQUENCY_LABELS: Record<AnnouncementFrequency, string> = {
  once: '仅一次',
  daily: '每日一次',
  launch: '每次冷启动',
  always: '常驻公告条',
};

export default function Announcements() {
  const { message } = App.useApp();
  const [rows, setRows] = useState<Announcement[]>([]);
  const [loading, setLoading] = useState(false);
  const [open, setOpen] = useState(false);
  const [editing, setEditing] = useState<Announcement | null>(null);
  const [form] = Form.useForm<FormValues>();

  const load = async () => {
    setLoading(true);
    try {
      setRows(await api.announcements.list());
    } catch (reason) {
      message.error((reason as Error).message);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  const openCreate = () => {
    setEditing(null);
    form.setFieldsValue({
      title: '',
      body: '',
      kind: 'notice',
      enabled: true,
      starts_at: null,
      ends_at: null,
      frequency: 'once',
      min_version: null,
      max_version: null,
    });
    setOpen(true);
  };

  const openEdit = (row: Announcement) => {
    setEditing(row);
    form.setFieldsValue(row);
    setOpen(true);
  };

  const submit = async () => {
    const values = await form.validateFields();
    const body: FormValues = {
      ...values,
      starts_at: values.starts_at || null,
      ends_at: values.ends_at || null,
      min_version: values.min_version || null,
      max_version: values.max_version || null,
    };
    try {
      if (editing) {
        await api.announcements.update(editing.id, body);
        message.success('公告已更新');
      } else {
        await api.announcements.create(body);
        message.success('公告已创建');
      }
      setOpen(false);
      await load();
    } catch (reason) {
      message.error((reason as Error).message);
    }
  };

  return (
    <>
      <Space style={{ marginBottom: 16 }}>
        <Button type="primary" onClick={openCreate}>
          新建公告
        </Button>
        <Button onClick={() => void load()}>刷新</Button>
      </Space>
      <Table
        rowKey="id"
        loading={loading}
        dataSource={rows}
        pagination={false}
        columns={[
          { title: '标题', dataIndex: 'title', ellipsis: true },
          {
            title: '类型',
            dataIndex: 'kind',
            width: 120,
            render: (value: AnnouncementKind) => KIND_LABELS[value] ?? value,
          },
          {
            title: '展示方式',
            dataIndex: 'frequency',
            width: 120,
            render: (value: AnnouncementFrequency) => FREQUENCY_LABELS[value] ?? value,
          },
          {
            title: '版本范围',
            width: 150,
            render: (_, row: Announcement) =>
              row.min_version || row.max_version
                ? `${row.min_version || '不限'} ~ ${row.max_version || '不限'}`
                : '全部版本',
          },
          {
            title: '启用',
            dataIndex: 'enabled',
            width: 80,
            render: (value: boolean) => (value ? '是' : '否'),
          },
          {
            title: '操作',
            width: 140,
            render: (_, row: Announcement) => (
              <Space>
                <Button size="small" onClick={() => openEdit(row)}>
                  编辑
                </Button>
                <Popconfirm
                  title="删除这条公告？"
                  onConfirm={async () => {
                    try {
                      await api.announcements.remove(row.id);
                      await load();
                    } catch (reason) {
                      message.error((reason as Error).message);
                    }
                  }}
                >
                  <Button size="small" danger>
                    删除
                  </Button>
                </Popconfirm>
              </Space>
            ),
          },
        ]}
      />
      <Modal
        title={editing ? '编辑公告' : '新建公告'}
        open={open}
        width={640}
        onCancel={() => setOpen(false)}
        onOk={() => void submit()}
        destroyOnClose
      >
        <Form form={form} layout="vertical">
          <Form.Item name="title" label="标题" rules={[{ required: true }]}>
            <Input maxLength={120} />
          </Form.Item>
          <Form.Item
            name="body"
            label="正文（纯文本，可换行）"
            extra="v0.1.x 旧客户端不渲染按钮、链接或 Markdown；请把下载页地址直接写在正文前两行（首页公告条也只显示正文前两行）。"
          >
            <Input.TextArea rows={5} maxLength={4000} />
          </Form.Item>
          <Form.Item
            name="kind"
            label="类型"
            extra="v0.1.0 已识别「更新提示」（update），无需改成普通通知。"
            rules={[{ required: true }]}
          >
            <Select<AnnouncementKind>
              options={[
                { value: 'notice', label: '普通通知' },
                { value: 'maintenance', label: '维护通知' },
                { value: 'urgent', label: '紧急消息' },
                { value: 'update', label: '更新提示' },
              ]}
            />
          </Form.Item>
          <Form.Item
            name="frequency"
            label="展示方式"
            extra="仅一次 / 每日一次 / 每次冷启动会在首页自动弹窗一次；常驻公告只显示在首页公告条，不自动弹窗。v0.1.x 每次冷启动或进程存活时回到前台（距上次拉取超过 30 分钟）才重新请求公告，且同一进程只自动弹窗一次；修改公告后请彻底结束 App 进程再冷启动验证。"
            rules={[{ required: true }]}
          >
            <Select<AnnouncementFrequency>
              options={[
                { value: 'once', label: '仅一次（弹窗一次）' },
                { value: 'daily', label: '每日一次（每天首次启动弹窗）' },
                { value: 'launch', label: '每次冷启动（弹窗一次）' },
                { value: 'always', label: '常驻公告条' },
              ]}
            />
          </Form.Item>
          <Form.Item name="enabled" label="启用" valuePropName="checked">
            <Switch />
          </Form.Item>
          <Form.Item
            name="min_version"
            label="最低版本（可空）"
            extra="按语义版本比较，例如 0.1.0；留空表示不限制。"
          >
            <Input placeholder="0.1.0" />
          </Form.Item>
          <Form.Item
            name="max_version"
            label="最高版本（可空）"
            extra="旧版过渡升级公告只针对尚未升级的 v0.1.x 时填 0.1.99（命中 0.1.0/0.1.1，排除 0.2.0）；留空会让 0.2.0 也收到旧版升级公告。"
          >
            <Input placeholder="0.1.99" />
          </Form.Item>
          <Form.Item
            name="starts_at"
            label="开始时间（ISO 8601，可空）"
            extra="留空立即生效；不带时区按 UTC 处理。"
          >
            <Input placeholder="2026-12-17T00:00:00+08:00" />
          </Form.Item>
          <Form.Item name="ends_at" label="结束时间（ISO 8601，可空）">
            <Input placeholder="2026-12-24T00:00:00+08:00" />
          </Form.Item>
        </Form>
      </Modal>
    </>
  );
}
